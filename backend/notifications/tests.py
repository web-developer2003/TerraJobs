"""Tests for off-request-path FCM dispatch (on_commit + executor + retry/chunking).

Follows the fake-sendable seam pattern: ``services._fcm_sendable`` is
monkeypatched per-test so nothing here ever hits Google. ``_get_firebase_app``
is also monkeypatched to return a truthy "configured" sentinel so
``_send_fcm_chunk`` doesn't short-circuit on the (unset in test settings)
``FIREBASE_CREDENTIALS`` gate.
"""
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.test import TestCase

from accounts.models import Role
from notifications import services
from notifications.models import DeviceToken, Notification

User = get_user_model()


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
