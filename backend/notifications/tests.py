"""Tests for off-request-path FCM dispatch (on_commit + executor + retry/chunking).

Follows the fake-sendable seam pattern: ``services._fcm_sendable`` is
monkeypatched per-test so nothing here ever hits Google. ``_get_firebase_app``
is also monkeypatched to return a truthy "configured" sentinel so
``_send_fcm_chunk`` doesn't short-circuit on the (unset in test settings)
``FIREBASE_CREDENTIALS`` gate.
"""
import os
from concurrent.futures import ThreadPoolExecutor
from decimal import Decimal
from unittest.mock import patch

from channels.db import database_sync_to_async
from channels.testing import WebsocketCommunicator
from django.contrib.auth import get_user_model
from django.test import TestCase, TransactionTestCase, override_settings
from django.urls import reverse
from rest_framework.test import APITestCase
from rest_framework_simplejwt.tokens import AccessToken

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from chat import services as chat_services
from chat.models import Conversation, Message
from config.asgi import application
from jobs import services as job_services
from jobs.models import JobDay
from notifications import services
from notifications.models import DeviceToken, Notification

User = get_user_model()
D = Decimal


class _FakeSendResponse:
    def __init__(self, success=True, exception=None):
        self.success = success
        self.exception = exception


class _FakeBatchResponse:
    def __init__(self, responses):
        self.responses = responses


class PushDispatchTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="pushee", phone="+998900000090", role=Role.WORKER,
            password="x",
        )
        self.token = DeviceToken.objects.create(
            user=self.user, token="tok-1", platform=DeviceToken.Platform.ANDROID,
        )
        self.calls = []
        self._orig_sendable = services._fcm_sendable
        services._fcm_sendable = self._fake_sendable
        self._orig_app = services._get_firebase_app
        services._get_firebase_app = lambda: object()  # truthy "configured" app
        self.addCleanup(self._restore)

    def _restore(self):
        services._fcm_sendable = self._orig_sendable
        services._get_firebase_app = self._orig_app

    def _fake_sendable(self, message, app):
        self.calls.append(message)
        return _FakeBatchResponse([_FakeSendResponse(success=True)] * len(message.tokens))

    def _drain(self, callbacks):
        for cb in callbacks:
            cb()
        # Wait for all submitted executor work to finish before asserting.
        services._FCM_EXECUTOR.shutdown(wait=True, cancel_futures=False)
        # Re-open the executor for subsequent tests (module-level singleton).
        services._FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4)

    def test_push_returns_before_fcm_send_happens(self):
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            notification = services.push(self.user, "Title", "Body", {"type": "test"})
        # push() returned already (and gave us the persisted Notification);
        # the fake sendable must NOT have been invoked yet — it only fires
        # once on_commit callbacks run AND the executor's submitted work
        # completes.
        self.assertIsInstance(notification, Notification)
        self.assertEqual(self.calls, [])

        self._drain(callbacks)

        self.assertEqual(len(self.calls), 1)
        self.assertEqual(self.calls[0].tokens, ["tok-1"])

    def test_push_no_devices_is_a_noop(self):
        other = User.objects.create_user(
            username="nodevices", phone="+998900000091", role=Role.WORKER,
            password="x",
        )
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            services.push(other, "Title", "Body", {"type": "test"})

        self._drain(callbacks)

        # Notification row is still persisted; no chunk was ever submitted.
        self.assertTrue(Notification.objects.filter(user=other).exists())
        self.assertEqual(self.calls, [])

    def test_retry_on_transient_failure(self):
        attempts = {"count": 0}

        def flaky_sendable(message, app):
            attempts["count"] += 1
            self.calls.append(message)
            if attempts["count"] == 1:
                raise ConnectionError("transient")
            return _FakeBatchResponse(
                [_FakeSendResponse(success=True)] * len(message.tokens)
            )

        services._fcm_sendable = flaky_sendable

        with patch.object(services, "_FCM_BACKOFF_BASE", 0):
            with self.captureOnCommitCallbacks(execute=False) as callbacks:
                services.push(self.user, "Title", "Body", {"type": "test"})
            self._drain(callbacks)

        self.assertEqual(attempts["count"], 2)
        self.assertEqual(len(self.calls), 2)

    def test_chunking_over_500_tokens(self):
        bulk_user = User.objects.create_user(
            username="bulkdevices", phone="+998900000092", role=Role.WORKER,
            password="x",
        )
        DeviceToken.objects.bulk_create([
            DeviceToken(
                user=bulk_user, token=f"bulk-tok-{i}",
                platform=DeviceToken.Platform.ANDROID,
            )
            for i in range(501)
        ])

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            services.push(bulk_user, "Title", "Body", {"type": "test"})

        self._drain(callbacks)

        self.assertEqual(len(self.calls), 2)
        chunk_lengths = sorted(len(message.tokens) for message in self.calls)
        self.assertEqual(chunk_lengths, [1, 500])

    # --- FCM payload correctness (data/route/channel/collapse/APNS) -----

    def _make_job_fixtures(self):
        """Minimal Job/HirerProfile/WorkerProfile fixtures for the payload-
        shape tests below — mirrors jobs.tests.JobFlowTests.setUp but skips
        wallet funding (unneeded here: we call notify_* helpers directly
        instead of driving the full job_services accept/attach flow). Both
        users get a device token so every notify_* call under test actually
        reaches ``_send_fcm_chunk``.
        """
        category = Category.objects.create(name="Cleaning")
        hirer_user = User.objects.create_user(
            username="hirer-push", phone="+998900000093", role=Role.HIRER,
            password="x",
        )
        hirer = HirerProfile.objects.get(user=hirer_user)
        worker_user = User.objects.create_user(
            username="worker-push", phone="+998900000094", role=Role.WORKER,
            password="x",
        )
        worker = WorkerProfile.objects.get(user=worker_user)
        DeviceToken.objects.create(
            user=hirer_user, token="hirer-tok", platform=DeviceToken.Platform.ANDROID,
        )
        DeviceToken.objects.create(
            user=worker_user, token="worker-tok", platform=DeviceToken.Platform.ANDROID,
        )
        job = job_services.post_job(
            hirer=hirer, category=category, title="Clean flat",
            city="Tashkent", days=2,
        )
        return job, hirer, worker

    def test_offer_payload_shape(self):
        job, hirer, worker = self._make_job_fixtures()

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            services.notify_offer_received(job, worker)
        self._drain(callbacks)

        notification = Notification.objects.get(user=worker.user)
        msg = self.calls[0]
        self.assertEqual(msg.data["type"], "offer")
        self.assertEqual(msg.data["route"], f"/job/{job.id}")
        self.assertEqual(msg.data["job_id"], str(job.id))
        self.assertEqual(msg.data["notification_id"], str(notification.id))
        self.assertNotIn("conversation_id", msg.data)
        self.assertEqual(msg.android.notification.channel_id, "offers")
        self.assertIsNone(msg.android.collapse_key)

    def test_chat_payload_shape_and_collapse_key(self):
        job, hirer, worker = self._make_job_fixtures()
        convo = Conversation.objects.create(job=job)
        convo.participants.add(hirer.user, worker.user)
        message = Message.objects.create(
            conversation=convo, sender=hirer.user, text="hello",
        )

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            services.notify_new_message(message)
        self._drain(callbacks)

        msg = self.calls[0]
        self.assertEqual(msg.data["type"], "chat")
        self.assertEqual(msg.data["route"], f"/chat/{convo.id}")
        self.assertEqual(msg.data["conversation_id"], str(convo.id))
        # C11: no Notification row backs a chat push, so there is no id to
        # send — the key must be entirely absent (client already tolerates
        # its absence per C4).
        self.assertNotIn("notification_id", msg.data)
        self.assertEqual(msg.android.notification.channel_id, "chat")
        self.assertEqual(msg.android.collapse_key, f"chat_{convo.id}")
        self.assertEqual(msg.android.notification.tag, f"chat_{convo.id}")

    def test_apns_config_shape(self):
        job, hirer, worker = self._make_job_fixtures()

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            services.notify_offer_received(job, worker)
        self._drain(callbacks)

        msg = self.calls[0]
        self.assertEqual(msg.apns.payload.aps.alert.title, "Job offer")
        self.assertEqual(msg.apns.payload.aps.sound, "default")
        self.assertTrue(msg.apns.payload.aps.content_available)
        self.assertEqual(msg.apns.payload.aps.badge, 1)

    # --- worker-thread DB safety (C7) ------------------------------------

    def test_prune_failure_is_logged_and_does_not_escape_worker(self):
        """A ``_prune_dead_tokens`` failure must be logged, not silently lost.

        ``_dispatch_fcm`` discards the Future from ``.submit()``, so if the
        exception weren't caught inside ``_send_fcm_chunk`` it would vanish
        into the executor with zero observability. Draining the executor
        (``ThreadPoolExecutor.shutdown(wait=True)``) must not raise even
        though the fake sendable succeeds and pruning always blows up.
        """
        def exploding_prune(tokens, response):
            raise RuntimeError("boom: prune blew up")

        with patch.object(services, "_prune_dead_tokens", exploding_prune):
            with self.assertLogs("notifications.services", level="ERROR") as log_ctx:
                with self.captureOnCommitCallbacks(execute=False) as callbacks:
                    services.push(self.user, "Title", "Body", {"type": "test"})
                # Must not raise: the prune failure is swallowed (after being
                # logged) inside the worker task, not propagated back here.
                self._drain(callbacks)

        self.assertEqual(len(self.calls), 1)  # the send itself still happened
        self.assertTrue(
            any("prune" in message.lower() for message in log_ctx.output),
        )

    def test_close_old_connections_called_after_send(self):
        """Every worker task must release its DB connection when it's done,
        since executor threads never see Django's ``request_finished`` signal
        (the normal trigger for ``close_old_connections()``)."""
        with patch.object(services, "close_old_connections") as mock_close:
            with self.captureOnCommitCallbacks(execute=False) as callbacks:
                services.push(self.user, "Title", "Body", {"type": "test"})
            self._drain(callbacks)

        mock_close.assert_called()

    def test_route_and_channel_per_kind(self):
        job, hirer, worker = self._make_job_fixtures()
        job.worker = worker
        job.save(update_fields=["worker"])
        job_day = JobDay.objects.create(
            job=job, day_index=1, commission_amount=D("1000"),
        )

        cases = [
            ("application", lambda: services.notify_application_received(job, worker), "offers"),
            ("attached", lambda: services.notify_worker_attached(job), "offers"),
            ("offer", lambda: services.notify_offer_received(job, worker), "offers"),
            ("offer_accepted", lambda: services.notify_offer_accepted(job, worker), "offers"),
            ("offer_declined", lambda: services.notify_offer_declined(job, worker), "offers"),
            ("offer_rescinded", lambda: services.notify_offer_rescinded(job, worker), "offers"),
            ("day_submitted", lambda: services.notify_day_submitted(job_day), "job_status"),
            ("day_confirmed", lambda: services.notify_day_confirmed(job_day), "job_status"),
        ]

        for kind, call, expected_channel in cases:
            with self.subTest(kind=kind):
                self.calls = []
                with self.captureOnCommitCallbacks(execute=False) as callbacks:
                    call()
                self._drain(callbacks)
                self.assertEqual(len(self.calls), 1)
                msg = self.calls[0]
                self.assertEqual(msg.data["type"], kind)
                self.assertEqual(msg.android.notification.channel_id, expected_channel)


class FirebaseGateTests(TestCase):
    """Block-review Finding 1: the ``FIREBASE_CREDENTIALS`` gate must be a
    hard no-op, not decorative.

    ``firebase_admin.initialize_app()`` called with zero credentials
    configured still *succeeds* — Application Default Credentials discovery
    is lazy and only fails later, at actual send time — so ``_get_firebase_
    app`` must refuse to call ``initialize_app()`` at all when neither
    ``FIREBASE_CREDENTIALS`` nor ``GOOGLE_APPLICATION_CREDENTIALS`` is
    configured. Otherwise every push would reach the real FCM SDK and only
    fail deep inside the C7 retry loop (or, on a machine with gcloud ADC
    configured, make a REAL call to Google) instead of no-op'ing here as
    documented.

    Unlike every other test class in this module, this one does NOT
    monkeypatch ``_get_firebase_app`` — the whole point is to exercise its
    real gate logic.
    """

    def setUp(self):
        # The module caches _firebase_app/_firebase_ready across calls
        # within a process; reset both so this test drives the real
        # initialisation logic instead of inheriting another test's
        # already-decided result (this is the only class in the module that
        # doesn't monkeypatch _get_firebase_app itself).
        self._orig_firebase_app = services._firebase_app
        self._orig_firebase_ready = services._firebase_ready
        services._firebase_app = None
        services._firebase_ready = False
        self._delete_default_firebase_app()

        self._orig_sendable = services._fcm_sendable
        self.sendable_calls = []
        services._fcm_sendable = self._unexpected_sendable

        self.user = User.objects.create_user(
            username="gate-user", phone="+998900000098", role=Role.WORKER,
            password="x",
        )
        DeviceToken.objects.create(
            user=self.user, token="gate-tok", platform=DeviceToken.Platform.ANDROID,
        )
        self.addCleanup(self._restore)

    def _unexpected_sendable(self, message, app):
        self.sendable_calls.append(message)
        raise AssertionError(
            "sendable must not be called when Firebase unconfigured"
        )

    def _delete_default_firebase_app(self):
        # Drop any real firebase_admin default app another test/process left
        # behind, so get_app() doesn't short-circuit our gate with a stale
        # app from outside this test.
        import firebase_admin
        try:
            firebase_admin.delete_app(firebase_admin.get_app())
        except ValueError:
            pass

    def _restore(self):
        services._fcm_sendable = self._orig_sendable
        services._firebase_app = self._orig_firebase_app
        services._firebase_ready = self._orig_firebase_ready
        self._delete_default_firebase_app()

    def _drain(self, callbacks):
        for cb in callbacks:
            cb()
        services._FCM_EXECUTOR.shutdown(wait=True, cancel_futures=False)
        services._FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4)

    def test_push_is_hard_noop_when_firebase_unconfigured(self):
        with patch.dict(os.environ, {}, clear=False):
            os.environ.pop("GOOGLE_APPLICATION_CREDENTIALS", None)
            with override_settings(FIREBASE_CREDENTIALS=None):
                with self.captureOnCommitCallbacks(execute=False) as callbacks:
                    notification = services.push(
                        self.user, "Title", "Body", {"type": "test"},
                    )
                # Drain must complete cleanly: the sentinel sendable would
                # raise AssertionError on an executor thread if it were ever
                # reached — the assertion below on ``sendable_calls`` is the
                # authoritative check (a worker-thread exception wouldn't
                # otherwise propagate to this thread via shutdown()).
                self._drain(callbacks)

        self.assertIsInstance(notification, Notification)
        self.assertEqual(self.sendable_calls, [])
        # No app was ever initialised — the gate returned None before
        # touching firebase_admin.initialize_app() at all.
        self.assertIsNone(services._firebase_app)
        import firebase_admin
        with self.assertRaises(ValueError):
            firebase_admin.get_app()


class DeadTokenPruningTests(TransactionTestCase):
    """Dead-token pruning (C9) must deactivate a token ONLY on a genuine
    ``messaging.UnregisteredError`` per-token response — never on a transient
    error, and never on any other FCM error class.

    Uses ``TransactionTestCase`` (real commits) rather than ``TestCase``:
    unlike every other test in this module, these actually let
    ``_prune_dead_tokens`` reach its ``DeviceToken.objects...update(...)``
    call, which runs on the background executor thread — a second SQLite
    connection. ``TestCase`` wraps each test in one outer transaction that's
    never truly committed (only simulated via ``captureOnCommitCallbacks``),
    so that connection holds a write lock for the whole test and a second
    connection's write blocks with "database is locked". In production this
    never happens: ``on_commit`` only fires after the real commit, so by the
    time the background thread writes, the row is already durably committed
    and lock-free. ``TransactionTestCase`` mirrors that real-commit timing
    (and, per Django, runs ``on_commit`` callbacks immediately/inline since
    there's no enclosing atomic block), so no ``captureOnCommitCallbacks``
    dance is needed here — call ``services.push()`` directly.
    """

    def setUp(self):
        self.user = User.objects.create_user(
            username="pushee-prune", phone="+998900000095", role=Role.WORKER,
            password="x",
        )
        self.token = DeviceToken.objects.create(
            user=self.user, token="tok-1", platform=DeviceToken.Platform.ANDROID,
        )
        self.calls = []
        self._orig_sendable = services._fcm_sendable
        self._orig_app = services._get_firebase_app
        services._get_firebase_app = lambda: object()  # truthy "configured" app
        self.addCleanup(self._restore)

    def _restore(self):
        services._fcm_sendable = self._orig_sendable
        services._get_firebase_app = self._orig_app

    def _drain(self):
        # push() has already submitted the FCM chunk to the executor by the
        # time it returns (on_commit runs inline in autocommit mode) — just
        # wait for that submitted work to finish before asserting.
        services._FCM_EXECUTOR.shutdown(wait=True, cancel_futures=False)
        services._FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4)

    def test_unregistered_token_deactivated(self):
        """A per-token ``UnregisteredError`` response is the one genuine
        durably-invalid signal FCM gives us — the token must be deactivated."""
        from firebase_admin import messaging

        def unregistered_sendable(message, app):
            self.calls.append(message)
            return _FakeBatchResponse([
                _FakeSendResponse(success=False, exception=messaging.UnregisteredError("gone")),
            ])

        services._fcm_sendable = unregistered_sendable

        services.push(self.user, "Title", "Body", {"type": "test"})
        self._drain()

        self.token.refresh_from_db()
        self.assertFalse(self.token.is_active)

    def test_transient_error_does_not_deactivate(self):
        """A chunk-level send failure (network/quota/etc.) that exhausts all
        retries must never reach pruning at all — the token stays active and
        eligible for a future retry, since no response object is ever
        produced (the send itself never succeeded)."""
        attempts = {"count": 0}

        def always_fails_sendable(message, app):
            attempts["count"] += 1
            self.calls.append(message)
            raise ConnectionError("transient")

        services._fcm_sendable = always_fails_sendable

        with patch.object(services, "_FCM_BACKOFF_BASE", 0):
            services.push(self.user, "Title", "Body", {"type": "test"})
            self._drain()

        self.assertEqual(attempts["count"], services._FCM_MAX_ATTEMPTS)
        self.token.refresh_from_db()
        self.assertTrue(self.token.is_active)

    def test_invalid_argument_no_longer_deactivates(self):
        """A non-``UnregisteredError`` per-token failure (e.g. a mismatched
        sender ID, or any other FCM error class) must leave the token active
        — only ``UnregisteredError`` is a durable invalid-token signal."""
        from firebase_admin import messaging

        def mismatch_sendable(message, app):
            self.calls.append(message)
            return _FakeBatchResponse([
                _FakeSendResponse(success=False, exception=messaging.SenderIdMismatchError("bad")),
            ])

        services._fcm_sendable = mismatch_sendable

        services.push(self.user, "Title", "Body", {"type": "test"})
        self._drain()

        self.token.refresh_from_db()
        self.assertTrue(self.token.is_active)

    def test_mixed_batch_only_invalid_tokens_deactivated(self):
        """A chunk with several tokens: only the one FCM reports as
        ``UnregisteredError`` gets deactivated; a transient per-token error
        and a success both leave their tokens active."""
        from firebase_admin import messaging

        other_token = DeviceToken.objects.create(
            user=self.user, token="tok-2", platform=DeviceToken.Platform.ANDROID,
        )
        mismatch_token = DeviceToken.objects.create(
            user=self.user, token="tok-3", platform=DeviceToken.Platform.ANDROID,
        )

        def mixed_sendable(message, app):
            self.calls.append(message)
            responses = []
            for token in message.tokens:
                if token == "tok-1":
                    responses.append(_FakeSendResponse(
                        success=False, exception=messaging.UnregisteredError("gone"),
                    ))
                elif token == "tok-3":
                    responses.append(_FakeSendResponse(
                        success=False, exception=messaging.SenderIdMismatchError("bad"),
                    ))
                else:
                    responses.append(_FakeSendResponse(success=True))
            return _FakeBatchResponse(responses)

        services._fcm_sendable = mixed_sendable

        services.push(self.user, "Title", "Body", {"type": "test"})
        self._drain()

        self.token.refresh_from_db()
        other_token.refresh_from_db()
        mismatch_token.refresh_from_db()
        self.assertFalse(self.token.is_active)
        self.assertTrue(other_token.is_active)
        self.assertTrue(mismatch_token.is_active)


class DeviceUnregisterTests(APITestCase):
    """POST /api/devices/unregister/ — logout-flow token teardown (C10).

    Locked contract (plan header #1): auth required, idempotent (unknown or
    already-inactive token -> 204), scoped to
    ``filter(token=token, user=request.user)`` so a token string belonging to
    another user is a silent no-op rather than touching their device.
    """

    def setUp(self):
        self.user = User.objects.create_user(
            username="unreguser", phone="+998900000091", role=Role.WORKER,
            password="x",
        )
        self.other = User.objects.create_user(
            username="otheruser", phone="+998900000092", role=Role.WORKER,
            password="x",
        )
        self.token = DeviceToken.objects.create(
            user=self.user, token="tok-unreg", platform=DeviceToken.Platform.ANDROID,
        )
        self.url = reverse("device-unregister")

    def test_unregister_deactivates_own_token(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(self.url, {"token": "tok-unreg"}, format="json")
        self.assertEqual(resp.status_code, 204)
        self.token.refresh_from_db()
        self.assertFalse(self.token.is_active)

    def test_unregister_unknown_token_is_idempotent(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(self.url, {"token": "no-such-token"}, format="json")
        self.assertEqual(resp.status_code, 204)

    def test_unregister_already_inactive_token_is_idempotent(self):
        self.token.is_active = False
        self.token.save(update_fields=["is_active"])
        self.client.force_authenticate(self.user)
        resp = self.client.post(self.url, {"token": "tok-unreg"}, format="json")
        self.assertEqual(resp.status_code, 204)

    def test_unregister_missing_token_is_bad_request(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(self.url, {}, format="json")
        self.assertEqual(resp.status_code, 400)

    def test_unregister_blank_token_is_bad_request(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(self.url, {"token": ""}, format="json")
        self.assertEqual(resp.status_code, 400)

    def test_unregister_requires_auth(self):
        resp = self.client.post(self.url, {"token": "tok-unreg"}, format="json")
        self.assertIn(resp.status_code, (401, 403))

    def test_unregister_does_not_affect_other_users_token(self):
        self.client.force_authenticate(self.other)
        resp = self.client.post(self.url, {"token": "tok-unreg"}, format="json")
        self.assertEqual(resp.status_code, 204)  # still idempotent-looking
        self.token.refresh_from_db()
        self.assertTrue(self.token.is_active)  # but NOT actually deactivated


class ChatPushVolumeTests(TestCase):
    """C11: a chat message dispatches a collapsing FCM push but writes NO
    ``Notification`` row and never goes through the notification-row
    broadcast (``_broadcast_ws``). Non-chat kinds are untouched, guarded here
    by ``test_offer_notification_unchanged_row_broadcast_and_push``.

    Phase G / G1 adds a *row-less* ``ws/user/`` signal on a separate seam
    (``_broadcast_chat_signal``, covered by ``ChatUserSocketSignalTests``);
    ``_broadcast_ws`` — which requires a persisted Notification — must still
    never be reached from the chat path, which is what the test below pins.
    """

    def setUp(self):
        category = Category.objects.create(name="Cleaning")
        hirer_user = User.objects.create_user(
            username="hirer-chatpush", phone="+998900000096", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=hirer_user)
        worker_user = User.objects.create_user(
            username="worker-chatpush", phone="+998900000097", role=Role.WORKER,
            password="x",
        )
        self.worker = WorkerProfile.objects.get(user=worker_user)
        DeviceToken.objects.create(
            user=worker_user, token="chatpush-tok", platform=DeviceToken.Platform.ANDROID,
        )
        self.job = job_services.post_job(
            hirer=self.hirer, category=category, title="Clean flat",
            city="Tashkent", days=2,
        )
        self.convo = Conversation.objects.create(job=self.job)
        self.convo.participants.add(hirer_user, worker_user)
        self.sender = hirer_user

        self.calls = []
        self._orig_sendable = services._fcm_sendable
        services._fcm_sendable = self._fake_sendable
        self._orig_app = services._get_firebase_app
        services._get_firebase_app = lambda: object()  # truthy "configured" app
        self.addCleanup(self._restore)

    def _restore(self):
        services._fcm_sendable = self._orig_sendable
        services._get_firebase_app = self._orig_app

    def _fake_sendable(self, message, app):
        self.calls.append(message)
        return _FakeBatchResponse([_FakeSendResponse(success=True)] * len(message.tokens))

    def _drain(self, callbacks):
        for cb in callbacks:
            cb()
        # Wait for all submitted executor work to finish before asserting
        # (mirrors PushDispatchTests._drain — .submit() doesn't block).
        services._FCM_EXECUTOR.shutdown(wait=True, cancel_futures=False)
        services._FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4)

    def test_chat_messages_do_not_create_notification_rows(self):
        before = Notification.objects.count()
        for i in range(5):
            msg = chat_services.post_message(
                conversation=self.convo, sender=self.sender, text=f"msg {i}",
            )
            services.notify_new_message(msg)
        self.assertEqual(Notification.objects.count(), before)

    def test_chat_messages_do_not_use_the_notification_row_broadcast(self):
        with patch.object(services, "_broadcast_ws") as mock_broadcast:
            with self.captureOnCommitCallbacks(execute=False) as callbacks:
                msg = chat_services.post_message(
                    conversation=self.convo, sender=self.sender, text="hi",
                )
                services.notify_new_message(msg)
            self._drain(callbacks)
        mock_broadcast.assert_not_called()

    def test_chat_messages_still_push_with_shared_collapse_key(self):
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            for i in range(3):
                msg = chat_services.post_message(
                    conversation=self.convo, sender=self.sender, text=f"msg {i}",
                )
                services.notify_new_message(msg)
        self._drain(callbacks)
        self.assertEqual(len(self.calls), 3)
        collapse_keys = {m.android.collapse_key for m in self.calls}
        self.assertEqual(collapse_keys, {f"chat_{self.convo.id}"})

    def test_chat_push_payload_shape_has_no_notification_id(self):
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            msg = chat_services.post_message(
                conversation=self.convo, sender=self.sender, text="hello",
            )
            services.notify_new_message(msg)
        self._drain(callbacks)
        self.assertEqual(len(self.calls), 1)
        sent = self.calls[0]
        self.assertNotIn("notification_id", sent.data)
        self.assertEqual(sent.data["type"], "chat")
        self.assertEqual(sent.data["route"], f"/chat/{self.convo.id}")
        self.assertEqual(sent.data["conversation_id"], str(self.convo.id))
        self.assertEqual(sent.android.notification.channel_id, "chat")
        self.assertEqual(sent.android.collapse_key, f"chat_{self.convo.id}")

    def test_offer_notification_unchanged_row_broadcast_and_push(self):
        """Regression guard: a non-chat kind must still create a Notification
        row, still broadcast on ws/user/, and still push — completely
        unaffected by C11's chat-only change."""
        before = Notification.objects.count()
        with patch.object(services, "_broadcast_ws") as mock_broadcast:
            with self.captureOnCommitCallbacks(execute=False) as callbacks:
                services.notify_offer_received(self.job, self.worker)
            self._drain(callbacks)
        self.assertEqual(Notification.objects.count(), before + 1)
        mock_broadcast.assert_called_once()
        self.assertEqual(len(self.calls), 1)
        self.assertEqual(self.calls[0].data["type"], "offer")


class _CapturingChannelLayer:
    """Minimal channel-layer stand-in: records every ``group_send``.

    Patched in via ``channels.layers.get_channel_layer`` (the broadcast
    helpers import it lazily inside the function body), so a test can assert
    exactly which groups were addressed and with what payload without needing
    a live consumer.
    """

    def __init__(self):
        self.sent = []

    async def group_send(self, group, message):
        self.sent.append((group, message))


class ChatUserSocketSignalTests(TestCase):
    """Phase G / G1: a chat message emits a lightweight ``chat_message`` frame
    on every non-sender participant's ``user_<id>`` group — while still
    creating NO ``Notification`` row (C11's rule stands).

    Before G1, a chat message reached the recipient live only if their
    ChatScreen (``ws/chat/<id>/``) happened to be open; anywhere else the
    badge waited on a 30s poll.
    """

    def setUp(self):
        category = Category.objects.create(name="Cleaning")
        self.sender = User.objects.create_user(
            username="hirer-gsig", phone="+998900000120", role=Role.HIRER,
            password="x",
        )
        hirer = HirerProfile.objects.get(user=self.sender)
        self.recipient = User.objects.create_user(
            username="worker-gsig", phone="+998900000121", role=Role.WORKER,
            password="x",
        )
        # A third participant proves the frame fans out to *every* non-sender.
        self.other_recipient = User.objects.create_user(
            username="worker2-gsig", phone="+998900000122", role=Role.WORKER,
            password="x",
        )
        self.job = job_services.post_job(
            hirer=hirer, category=category, title="Clean flat",
            city="Tashkent", days=2,
        )
        self.convo = Conversation.objects.create(job=self.job)
        self.convo.participants.add(
            self.sender, self.recipient, self.other_recipient,
        )

    def _send_chat_message(self, text):
        layer = _CapturingChannelLayer()
        with patch("channels.layers.get_channel_layer", return_value=layer):
            with self.captureOnCommitCallbacks(execute=True):
                message = chat_services.post_message(
                    conversation=self.convo, sender=self.sender, text=text,
                )
                services.notify_new_message(message)
        return message, layer

    def test_frame_goes_to_every_participant_except_the_sender(self):
        _, layer = self._send_chat_message("Salom")

        groups = sorted(group for group, _ in layer.sent)
        self.assertEqual(groups, sorted([
            f"user_{self.recipient.id}", f"user_{self.other_recipient.id}",
        ]))
        self.assertNotIn(f"user_{self.sender.id}", groups)

    def test_frame_shape_and_no_notification_row(self):
        before = Notification.objects.count()
        message, layer = self._send_chat_message("Salom dunyo")

        # C11 still holds: chat never writes a row.
        self.assertEqual(Notification.objects.count(), before)

        group, envelope = layer.sent[0]
        # Rides the existing relay type the UserConsumer already forwards.
        self.assertEqual(envelope["type"], "notify.event")
        self.assertEqual(envelope["payload"], {
            "type": "chat_message",
            "conversation_id": self.convo.id,
            "message_id": message.id,
            "sender_id": self.sender.id,
            "preview": "Salom dunyo",
            "created_at": message.created_at.isoformat(),
        })

    def test_preview_is_truncated(self):
        long_text = "a" * 300
        message, layer = self._send_chat_message(long_text)

        payload = layer.sent[0][1]["payload"]
        self.assertEqual(len(payload["preview"]), 80)
        self.assertEqual(payload["preview"], long_text[:80])
        # The stored message is untouched — only the wire preview is clipped.
        self.assertEqual(message.text, long_text)


class ChatSignalRelayTests(TestCase):
    """The ``UserConsumer`` must forward the new ``chat_message`` frame
    verbatim — it's additive, and the consumer relays any ``notify.event``
    payload without inspecting its ``type``."""

    async def test_chat_signal_reaches_an_open_user_socket(self):
        user = await database_sync_to_async(User.objects.create_user)(
            username="gsig-relay", phone="+998900000123",
            role=Role.WORKER, password="x")
        token = await database_sync_to_async(
            lambda: str(AccessToken.for_user(user)))()

        comm = WebsocketCommunicator(application, f"/ws/user/?token={token}")
        connected, _ = await comm.connect()
        self.assertTrue(connected)
        await comm.receive_json_from()  # discard the connect-time snapshot

        payload = {
            "type": "chat_message", "conversation_id": 7, "message_id": 42,
            "sender_id": 3, "preview": "Salom", "created_at": "2026-07-22T00:00:00+00:00",
        }
        await database_sync_to_async(services._broadcast_chat_signal)(
            [user.id], payload,
        )

        self.assertEqual(await comm.receive_json_from(timeout=2), payload)
        await comm.disconnect()


class UserConsumerSnapshotTests(TestCase):
    """Task C13: the connect-time greeting on ws/user/ is a snapshot frame
    (unread count + latest notification id), replacing the old bare
    {"type": "connected"} greeting. Exactly one frame is sent on connect."""

    async def _connect(self, user):
        token = await database_sync_to_async(
            lambda: str(AccessToken.for_user(user)))()
        comm = WebsocketCommunicator(application, f"/ws/user/?token={token}")
        connected, _ = await comm.connect()
        self.assertTrue(connected)
        return comm

    async def test_snapshot_null_latest_id_when_no_notifications(self):
        user = await database_sync_to_async(User.objects.create_user)(
            username="snaptest-none", phone="+998900000099",
            role=Role.WORKER, password="x")

        comm = await self._connect(user)
        frame = await comm.receive_json_from()
        self.assertEqual(
            frame, {"type": "snapshot", "unread": 0, "latest_id": None})
        await comm.disconnect()

    async def test_snapshot_reports_unread_count_and_newest_id(self):
        from django.utils import timezone

        user = await database_sync_to_async(User.objects.create_user)(
            username="snaptest-mixed", phone="+998900000100",
            role=Role.WORKER, password="x")
        oldest = await database_sync_to_async(Notification.objects.create)(
            user=user, title="A", body="a")
        await database_sync_to_async(Notification.objects.create)(
            user=user, title="B", body="b")
        newest = await database_sync_to_async(Notification.objects.create)(
            user=user, title="C", body="c")
        # Mark the oldest read so unread (2) diverges from the total (3).
        oldest.read_at = timezone.now()
        await database_sync_to_async(oldest.save)(update_fields=["read_at"])

        comm = await self._connect(user)
        frame = await comm.receive_json_from()
        self.assertEqual(
            frame, {"type": "snapshot", "unread": 2, "latest_id": newest.id})
        await comm.disconnect()

    async def test_snapshot_is_the_only_frame_sent_on_connect(self):
        user = await database_sync_to_async(User.objects.create_user)(
            username="snaptest-only", phone="+998900000101",
            role=Role.WORKER, password="x")
        await database_sync_to_async(Notification.objects.create)(
            user=user, title="A", body="a")

        comm = await self._connect(user)
        frame = await comm.receive_json_from()
        self.assertEqual(frame["type"], "snapshot")
        self.assertNotEqual(frame["type"], "connected")
        # Nothing else queued on connect.
        self.assertTrue(await comm.receive_nothing(timeout=0.2))
        await comm.disconnect()


class MultiWorkerNotificationTargetTests(TestCase):
    """GJ3: with several workers on one job, every notification must reach the
    worker it is actually about — ``Job.worker`` only mirrors the FIRST
    assignment, so anything routed through it silently pushes to worker #1."""

    def setUp(self):
        from wallet import services as wallet_services

        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="nm-h", phone="+998900000500", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)

        def _worker(username, phone):
            user = User.objects.create_user(
                username=username, phone=phone, role=Role.WORKER, password="x")
            profile = WorkerProfile.objects.get(user=user)
            profile.daily_rate = D("100000")
            profile.save(update_fields=["daily_rate"])
            wallet_services.top_up(user.wallet, D("100000"))
            return user, profile

        self.a_user, self.worker_a = _worker("nm-a", "+998900000501")
        self.b_user, self.worker_b = _worker("nm-b", "+998900000502")

        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Move a piano",
            city="Tashkent", days=1, workers_needed=2)
        self.job = job_services.attach_worker(
            job=self.job, worker_profile=self.worker_a)

    @staticmethod
    def _pushes(mock_push, kind):
        return [
            call for call in mock_push.call_args_list
            if (call.kwargs.get("data") or {}).get("type") == kind
        ]

    def test_attaching_the_second_worker_notifies_that_worker(self):
        with patch.object(services, "push") as mock_push:
            self.job = job_services.attach_worker(
                job=self.job, worker_profile=self.worker_b)
        calls = self._pushes(mock_push, "attached")
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0].args[0], self.b_user)
        # Job.worker still points at the FIRST worker.
        self.job.refresh_from_db()
        self.assertEqual(self.job.worker_id, self.worker_a.id)

    def test_notify_worker_attached_accepts_an_explicit_worker(self):
        self.job = job_services.attach_worker(
            job=self.job, worker_profile=self.worker_b)
        with patch.object(services, "push") as mock_push:
            services.notify_worker_attached(
                self.job, worker_profile=self.worker_a)
        self.assertEqual(mock_push.call_args.args[0], self.a_user)

    def test_confirming_a_day_notifies_that_days_own_worker(self):
        self.job = job_services.attach_worker(
            job=self.job, worker_profile=self.worker_b)
        day_b = JobDay.objects.get(
            job=self.job, assignment__worker=self.worker_b, day_index=1)
        job_services.mark_proof_uploaded(job_day=day_b)
        with patch.object(services, "push") as mock_push:
            job_services.confirm_day(job_day=day_b)
        calls = self._pushes(mock_push, "day_confirmed")
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0].args[0], self.b_user)

    def test_confirming_worker_a_day_still_notifies_worker_a(self):
        self.job = job_services.attach_worker(
            job=self.job, worker_profile=self.worker_b)
        day_a = JobDay.objects.get(
            job=self.job, assignment__worker=self.worker_a, day_index=1)
        job_services.mark_proof_uploaded(job_day=day_a)
        with patch.object(services, "push") as mock_push:
            job_services.confirm_day(job_day=day_a)
        calls = self._pushes(mock_push, "day_confirmed")
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0].args[0], self.a_user)

    def test_day_submitted_names_the_worker_who_submitted(self):
        """Without the name a crew job pushes N indistinguishable "please
        confirm" notifications to the hirer."""
        self.b_user.first_name = "Bekzod"
        self.b_user.save(update_fields=["first_name"])
        self.job = job_services.attach_worker(
            job=self.job, worker_profile=self.worker_b)
        day_b = JobDay.objects.get(
            job=self.job, assignment__worker=self.worker_b, day_index=1)

        with patch.object(services, "push") as mock_push:
            job_services.mark_proof_uploaded(job_day=day_b)

        calls = self._pushes(mock_push, "day_submitted")
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0].args[0], self.hirer_user)
        body = calls[0].kwargs["body"]
        self.assertIn("Bekzod", body)
        self.assertNotIn(self.a_user.phone, body)

    def test_day_submitted_falls_back_for_a_legacy_orphan_day(self):
        """Pre-JobAssignment days have no assignment; the legacy Job.worker
        mirror still has to name someone rather than crash."""
        orphan = JobDay.objects.create(
            job=self.job, day_index=9, commission_amount=D("1000"))
        with patch.object(services, "push") as mock_push:
            services.notify_day_submitted(orphan)
        calls = self._pushes(mock_push, "day_submitted")
        self.assertEqual(len(calls), 1)
        self.assertIn(self.a_user.phone, calls[0].kwargs["body"])
