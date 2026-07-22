"""Tests for per-category notification preferences (Phase F / GB2).

Covers three things:
  1. The ``GET``/``PATCH /api/me/notification-settings/`` endpoint.
  2. The FCM mute gate in the send path — a muted category suppresses ONLY
     the OS push; the in-app Notification row and websocket broadcast still
     fire. Chat pushes (which have no row/broadcast) honour a muted "chat"
     category too.
  3. ``NotificationPreference.load`` singleton behaviour.

Reuses the established fake-sendable seam (``services._fcm_sendable`` +
``services._get_firebase_app``) so nothing here ever hits Google.
"""
from concurrent.futures import ThreadPoolExecutor
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.test import TestCase
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from chat import services as chat_services
from chat.models import Conversation
from jobs import services as job_services
from notifications import services
from notifications.models import DeviceToken, Notification, NotificationPreference

User = get_user_model()


class _FakeSendResponse:
    def __init__(self, success=True, exception=None):
        self.success = success
        self.exception = exception


class _FakeBatchResponse:
    def __init__(self, responses):
        self.responses = responses


class _CapturingChannelLayer:
    """Records ``group_send`` calls (mirrors notifications.tests)."""

    def __init__(self):
        self.sent = []

    async def group_send(self, group, message):
        self.sent.append((group, message))


class NotificationSettingsEndpointTests(APITestCase):
    """GET/PATCH /api/me/notification-settings/ (locked contract #5)."""

    def setUp(self):
        self.user = User.objects.create_user(
            username="prefuser", phone="+998900000200", role=Role.WORKER,
            password="x",
        )
        self.url = reverse("notification-settings")

    def test_get_returns_defaults_all_true(self):
        self.client.force_authenticate(self.user)
        resp = self.client.get(self.url)
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(
            resp.json(),
            {"chat": True, "offers": True, "job_status": True},
        )

    def test_get_requires_auth(self):
        resp = self.client.get(self.url)
        self.assertIn(resp.status_code, (401, 403))

    def test_patch_requires_auth(self):
        resp = self.client.patch(self.url, {"offers": False}, format="json")
        self.assertIn(resp.status_code, (401, 403))

    def test_patch_one_key_updates_only_it(self):
        self.client.force_authenticate(self.user)
        resp = self.client.patch(self.url, {"offers": False}, format="json")
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(
            resp.json(),
            {"chat": True, "offers": False, "job_status": True},
        )
        pref = NotificationPreference.objects.get(user=self.user)
        self.assertTrue(pref.chat)
        self.assertFalse(pref.offers)
        self.assertTrue(pref.job_status)

    def test_patch_persists_across_requests(self):
        self.client.force_authenticate(self.user)
        self.client.patch(self.url, {"chat": False}, format="json")
        resp = self.client.get(self.url)
        self.assertEqual(
            resp.json(),
            {"chat": False, "offers": True, "job_status": True},
        )

    def test_patch_does_not_create_duplicate_rows(self):
        self.client.force_authenticate(self.user)
        self.client.patch(self.url, {"offers": False}, format="json")
        self.client.patch(self.url, {"job_status": False}, format="json")
        self.assertEqual(
            NotificationPreference.objects.filter(user=self.user).count(), 1,
        )


class NotificationPreferenceModelTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="loaduser", phone="+998900000201", role=Role.WORKER,
            password="x",
        )

    def test_load_is_singleton(self):
        first = NotificationPreference.load(self.user)
        second = NotificationPreference.load(self.user)
        self.assertEqual(first.pk, second.pk)
        self.assertEqual(
            NotificationPreference.objects.filter(user=self.user).count(), 1,
        )

    def test_load_defaults_all_true(self):
        pref = NotificationPreference.load(self.user)
        self.assertTrue(pref.chat)
        self.assertTrue(pref.offers)
        self.assertTrue(pref.job_status)


class FcmMuteGateTests(TestCase):
    """A muted category suppresses only the OS push; the Notification row and
    the ws/user/ broadcast still fire. Chat (row-less) honours the mute too.
    """

    def setUp(self):
        category = Category.objects.create(name="Cleaning")
        hirer_user = User.objects.create_user(
            username="hirer-mute", phone="+998900000202", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=hirer_user)
        worker_user = User.objects.create_user(
            username="worker-mute", phone="+998900000203", role=Role.WORKER,
            password="x",
        )
        self.worker = WorkerProfile.objects.get(user=worker_user)
        self.worker_user = worker_user
        DeviceToken.objects.create(
            user=worker_user, token="mute-tok",
            platform=DeviceToken.Platform.ANDROID,
        )
        self.job = job_services.post_job(
            hirer=self.hirer, category=category, title="Clean flat",
            city="Tashkent", days=2,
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
        return _FakeBatchResponse(
            [_FakeSendResponse(success=True)] * len(message.tokens)
        )

    def _drain(self, callbacks):
        for cb in callbacks:
            cb()
        services._FCM_EXECUTOR.shutdown(wait=True, cancel_futures=False)
        services._FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4)

    def test_muted_offers_keeps_row_and_ws_but_sends_no_fcm(self):
        NotificationPreference.objects.create(
            user=self.worker_user, offers=False,
        )
        with patch.object(services, "_broadcast_ws") as mock_broadcast:
            with self.captureOnCommitCallbacks(execute=False) as callbacks:
                services.notify_offer_received(self.job, self.worker)
            self._drain(callbacks)

        # In-app row still written; WS broadcast still fired; NO FCM.
        self.assertTrue(
            Notification.objects.filter(user=self.worker_user).exists()
        )
        mock_broadcast.assert_called_once()
        self.assertEqual(self.calls, [])

    def test_unmuted_category_still_sends_fcm(self):
        # Offers muted, but job_status left at its default (True) — a
        # job_status push must still reach FCM.
        NotificationPreference.objects.create(
            user=self.worker_user, offers=False,
        )
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            services.push(
                self.worker_user, "Work confirmed", "Day 1 confirmed",
                {"type": "day_confirmed", "job_id": self.job.id},
            )
        self._drain(callbacks)
        self.assertEqual(len(self.calls), 1)
        self.assertEqual(self.calls[0].tokens, ["mute-tok"])

    def test_default_prefs_send_fcm(self):
        # No preferences row exists yet: load() creates all-True defaults, so
        # the push goes out.
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            services.notify_offer_received(self.job, self.worker)
        self._drain(callbacks)
        self.assertEqual(len(self.calls), 1)

    def test_muted_chat_sends_no_fcm(self):
        NotificationPreference.objects.create(
            user=self.worker_user, chat=False,
        )
        convo = Conversation.objects.create(job=self.job)
        convo.participants.add(self.hirer.user, self.worker_user)
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            msg = chat_services.post_message(
                conversation=convo, sender=self.hirer.user, text="hi",
            )
            services.notify_new_message(msg)
        self._drain(callbacks)
        self.assertEqual(self.calls, [])
        # Chat is row-less: still no Notification row either way.
        self.assertFalse(
            Notification.objects.filter(user=self.worker_user).exists()
        )

    def test_muted_chat_still_gets_the_in_app_ws_signal(self):
        """The mute gate is FCM-only and must not be over-applied.

        A muted "chat" category suppresses the OS push, but the Phase G / G1
        ``chat_message`` frame on ``ws/user/`` still goes out: it drives the
        in-app unread badge, not an OS notification. Muting chat notifications
        must not silently break the unread count.
        """
        NotificationPreference.objects.create(
            user=self.worker_user, chat=False,
        )
        convo = Conversation.objects.create(job=self.job)
        convo.participants.add(self.hirer.user, self.worker_user)

        layer = _CapturingChannelLayer()
        with patch("channels.layers.get_channel_layer", return_value=layer):
            with self.captureOnCommitCallbacks(execute=True):
                msg = chat_services.post_message(
                    conversation=convo, sender=self.hirer.user, text="hi",
                )
                services.notify_new_message(msg)
        services._FCM_EXECUTOR.shutdown(wait=True, cancel_futures=False)
        services._FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4)

        self.assertEqual(self.calls, [])  # OS push suppressed...
        # ...but the in-app signal still reached the muted recipient.
        self.assertEqual(
            [group for group, _ in layer.sent], [f"user_{self.worker_user.id}"],
        )
        payload = layer.sent[0][1]["payload"]
        self.assertEqual(payload["type"], "chat_message")
        self.assertEqual(payload["message_id"], msg.id)
        self.assertEqual(payload["conversation_id"], convo.id)

    def test_unmuted_chat_still_sends_fcm(self):
        # chat left at default True.
        convo = Conversation.objects.create(job=self.job)
        convo.participants.add(self.hirer.user, self.worker_user)
        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            msg = chat_services.post_message(
                conversation=convo, sender=self.hirer.user, text="hi",
            )
            services.notify_new_message(msg)
        self._drain(callbacks)
        self.assertEqual(len(self.calls), 1)
