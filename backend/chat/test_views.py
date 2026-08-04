import asyncio
from unittest.mock import patch

from channels.db import database_sync_to_async
from channels.testing import WebsocketCommunicator
from django.contrib.auth import get_user_model
from django.test import TestCase
from django.urls import reverse
from rest_framework.test import APITestCase
from rest_framework_simplejwt.tokens import AccessToken

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from config.asgi import application
from jobs import services as job_services
from chat import services as chat_services
from chat.models import Conversation, Message

User = get_user_model()


class _CapturingChannelLayer:
    """Records ``group_send`` calls so a test can assert on the exact frames
    broadcast without standing up a consumer."""

    def __init__(self):
        self.sent = []

    async def group_send(self, group, message):
        self.sent.append((group, message))


class ConversationUnreadTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="chirer1", phone="+998900000098", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="cworker1", phone="+998900000099", role=Role.WORKER,
            password="x")
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=1)
        # Created directly via the ORM (not get_or_create_conversation, which
        # requires the worker to already have an application) — this test only
        # needs an existing conversation + messages.
        self.conversation = Conversation.objects.create(job=self.job)
        self.conversation.participants.add(self.hirer_user, self.worker_user)
        chat_services.post_message(
            conversation=self.conversation, sender=self.worker_user, text="hi")
        chat_services.post_message(
            conversation=self.conversation, sender=self.worker_user, text="hi2")
        self.client.force_authenticate(self.hirer_user)

    def test_conversation_list_annotates_unread_count_for_recipient(self):
        resp = self.client.get(reverse("conversations"))
        self.assertEqual(resp.data["results"][0]["unread_count"], 2)

    def test_conversation_serializes_job_title(self):
        # #4: chat titles show the job name, not a number.
        resp = self.client.get(reverse("conversations"))
        self.assertEqual(resp.data["results"][0]["job_title"], "Clean flat")

    def test_sender_sees_zero_unread_for_their_own_conversation(self):
        self.client.force_authenticate(self.worker_user)
        resp = self.client.get(reverse("conversations"))
        self.assertEqual(resp.data["results"][0]["unread_count"], 0)

    def test_unread_count_endpoint_sums_across_conversations(self):
        resp = self.client.get(reverse("conversations-unread-count"))
        self.assertEqual(resp.data, {"unread": 2})

    def test_reading_a_conversation_zeroes_its_unread_count(self):
        # GET the messages endpoint fires the existing mark-as-read side effect.
        self.client.get(reverse("messages", args=[self.conversation.id]))
        resp = self.client.get(reverse("conversations"))
        self.assertEqual(resp.data["results"][0]["unread_count"], 0)
        resp2 = self.client.get(reverse("conversations-unread-count"))
        self.assertEqual(resp2.data, {"unread": 0})

    def test_own_messages_never_count_as_unread(self):
        # A message the hirer themselves sent must not inflate their own badge.
        chat_services.post_message(
            conversation=self.conversation, sender=self.hirer_user, text="reply")
        resp = self.client.get(reverse("conversations-unread-count"))
        self.assertEqual(resp.data, {"unread": 2})

    def test_unread_count_endpoint_requires_auth(self):
        self.client.force_authenticate(None)
        resp = self.client.get(reverse("conversations-unread-count"))
        self.assertIn(resp.status_code, (401, 403))

    def test_unread_count_excludes_other_users_conversations(self):
        # A stranger not in this conversation sees zero.
        stranger = User.objects.create_user(
            username="stranger1", phone="+998900000097", role=Role.WORKER,
            password="x")
        self.client.force_authenticate(stranger)
        resp = self.client.get(reverse("conversations-unread-count"))
        self.assertEqual(resp.data, {"unread": 0})


class RestReadReceiptBroadcastTests(APITestCase):
    """Phase G / G1: the REST mark-read side effect (GET the messages
    endpoint) must tell the SENDER, over the conversation group, exactly which
    message ids it just flipped."""

    def setUp(self):
        category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="rr-hirer", phone="+998900000130", role=Role.HIRER,
            password="x")
        hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="rr-worker", phone="+998900000131", role=Role.WORKER,
            password="x")
        self.job = job_services.post_job(
            hirer=hirer, category=category, title="Clean flat",
            city="Tashkent", days=1)
        self.conversation = Conversation.objects.create(job=self.job)
        self.conversation.participants.add(self.hirer_user, self.worker_user)
        self.first = chat_services.post_message(
            conversation=self.conversation, sender=self.worker_user, text="hi")
        self.second = chat_services.post_message(
            conversation=self.conversation, sender=self.worker_user, text="hi2")
        self.url = reverse("messages", args=[self.conversation.id])

    def _get_messages(self, user):
        layer = _CapturingChannelLayer()
        self.client.force_authenticate(user)
        with patch("channels.layers.get_channel_layer", return_value=layer):
            with self.captureOnCommitCallbacks(execute=True):
                resp = self.client.get(self.url)
        self.assertEqual(resp.status_code, 200)
        return layer

    def test_rest_send_broadcasts_the_message_to_the_conversation_group(self):
        """A REST-sent message must reach an open chat screen.

        Only the websocket send path used to group_send, so a message posted
        over REST left the recipient's open thread frozen until reload — the
        exact "not updating right after sending from the other side" report.
        """
        layer = _CapturingChannelLayer()
        self.client.force_authenticate(self.hirer_user)
        with patch("channels.layers.get_channel_layer", return_value=layer):
            with self.captureOnCommitCallbacks(execute=True):
                resp = self.client.post(self.url, {"text": "over rest"})
        self.assertEqual(resp.status_code, 201, resp.data)

        chat_frames = [
            (g, e) for g, e in layer.sent
            if e.get("type") == "chat.message"
        ]
        self.assertEqual(len(chat_frames), 1, layer.sent)
        group, envelope = chat_frames[0]
        self.assertEqual(group, f"chat_{self.conversation.id}")
        payload = envelope["message"]
        self.assertEqual(payload["text"], "over rest")
        self.assertEqual(payload["sender"], self.hirer_user.id)
        self.assertEqual(payload["conversation"], self.conversation.id)
        self.assertIn("id", payload)
        self.assertIn("created_at", payload)

    def test_rest_get_broadcasts_the_ids_it_flipped(self):
        layer = self._get_messages(self.hirer_user)

        self.assertEqual(len(layer.sent), 1)
        group, envelope = layer.sent[0]
        self.assertEqual(group, f"chat_{self.conversation.id}")
        self.assertEqual(envelope["type"], "messages.read")
        payload = envelope["payload"]
        self.assertEqual(payload["type"], "messages_read")
        self.assertEqual(payload["conversation_id"], self.conversation.id)
        self.assertEqual(payload["reader_id"], self.hirer_user.id)
        self.assertEqual(
            sorted(payload["message_ids"]), sorted([self.first.id, self.second.id]),
        )
        self.assertTrue(payload["read_at"])

    def test_second_get_broadcasts_nothing(self):
        """Nothing left unread -> no receipt at all (no re-marking, no loop)."""
        self._get_messages(self.hirer_user)
        layer = self._get_messages(self.hirer_user)
        self.assertEqual(layer.sent, [])

    def test_sender_reading_their_own_messages_broadcasts_nothing(self):
        """A sender never "reads" their own messages, so their GET flips
        nothing and emits no receipt."""
        layer = self._get_messages(self.worker_user)
        self.assertEqual(layer.sent, [])
        self.first.refresh_from_db()
        self.assertIsNone(self.first.read_at)


class ChatConsumerReadReceiptTests(TestCase):
    """C16 fix: a message delivered over the conversation websocket to a
    recipient (whose ChatScreen is therefore open) is marked read server-side,
    so the chat badge never counts messages the user is actively viewing."""

    async def _connect(self, user, conversation_id):
        token = await database_sync_to_async(
            lambda: str(AccessToken.for_user(user)))()
        comm = WebsocketCommunicator(
            application, f"/ws/chat/{conversation_id}/?token={token}")
        connected, _ = await comm.connect()
        self.assertTrue(connected)
        return comm

    async def test_ws_delivered_message_is_marked_read_for_the_recipient(self):
        def _setup():
            category = Category.objects.create(name="Cleaning")
            hirer_user = User.objects.create_user(
                username="wsh", phone="+998900000110", role=Role.HIRER,
                password="x")
            hirer = HirerProfile.objects.get(user=hirer_user)
            worker_user = User.objects.create_user(
                username="wsw", phone="+998900000111", role=Role.WORKER,
                password="x")
            job = job_services.post_job(
                hirer=hirer, category=category, title="Clean", city="Tashkent",
                days=1)
            conv = Conversation.objects.create(job=job)
            conv.participants.add(hirer_user, worker_user)
            return hirer_user, worker_user, conv

        hirer_user, worker_user, conv = await database_sync_to_async(_setup)()

        # Both have the chat open -> both sockets joined the conversation group.
        hirer_comm = await self._connect(hirer_user, conv.id)
        worker_comm = await self._connect(worker_user, conv.id)

        # Worker sends; the hirer's socket receives it while viewing.
        await worker_comm.send_json_to({"text": "Salom"})
        await hirer_comm.receive_json_from()
        await worker_comm.receive_json_from()

        @database_sync_to_async
        def _hirer_unread():
            return (
                Message.objects.filter(conversation=conv, read_at__isnull=True)
                .exclude(sender=hirer_user)
                .count()
            )

        # The recipient consumer marks read just after sending; poll briefly so
        # the assertion isn't racing that awaited write.
        unread = await _hirer_unread()
        for _ in range(25):
            if unread == 0:
                break
            await asyncio.sleep(0.02)
            unread = await _hirer_unread()
        self.assertEqual(unread, 0,
                         "a WS-delivered message must be read for the recipient")

        # The SENDER's own message is never counted against them regardless.
        @database_sync_to_async
        def _worker_unread():
            return (
                Message.objects.filter(conversation=conv, read_at__isnull=True)
                .exclude(sender=worker_user)
                .count()
            )
        self.assertEqual(await _worker_unread(), 0)

        await hirer_comm.disconnect()
        await worker_comm.disconnect()

    async def test_ws_mark_read_broadcasts_a_receipt_to_the_sender(self):
        """Phase G / G1: when the recipient's open socket marks a message read,
        a ``messages_read`` frame naming that id reaches the SENDER over the
        conversation group (Telegram-style receipt)."""
        def _setup():
            category = Category.objects.create(name="Cleaning")
            hirer_user = User.objects.create_user(
                username="wsrr-h", phone="+998900000132", role=Role.HIRER,
                password="x")
            hirer = HirerProfile.objects.get(user=hirer_user)
            worker_user = User.objects.create_user(
                username="wsrr-w", phone="+998900000133", role=Role.WORKER,
                password="x")
            job = job_services.post_job(
                hirer=hirer, category=category, title="Clean", city="Tashkent",
                days=1)
            conv = Conversation.objects.create(job=job)
            conv.participants.add(hirer_user, worker_user)
            return hirer_user, worker_user, conv

        hirer_user, worker_user, conv = await database_sync_to_async(_setup)()

        hirer_comm = await self._connect(hirer_user, conv.id)
        worker_comm = await self._connect(worker_user, conv.id)

        await worker_comm.send_json_to({"text": "Salom"})
        sent = await worker_comm.receive_json_from()   # the message echo
        await hirer_comm.receive_json_from()           # the hirer's copy

        # The hirer's socket marked it read -> a receipt lands on the sender's
        # socket naming exactly that message id.
        receipt = await worker_comm.receive_json_from(timeout=2)
        self.assertEqual(receipt["type"], "messages_read")
        self.assertEqual(receipt["conversation_id"], conv.id)
        self.assertEqual(receipt["reader_id"], hirer_user.id)
        self.assertEqual(receipt["message_ids"], [sent["id"]])
        self.assertTrue(receipt["read_at"])

        # The receipt is a pure relay: seeing it must not trigger another
        # mark-read / receipt (no ping-pong around the group).
        await hirer_comm.receive_json_from(timeout=2)  # hirer's copy of it
        self.assertTrue(await worker_comm.receive_nothing(timeout=0.3))
        self.assertTrue(await hirer_comm.receive_nothing(timeout=0.3))

        await hirer_comm.disconnect()
        await worker_comm.disconnect()


class MultiWorkerConversationTests(APITestCase):
    """GJ3: with `workers_needed > 1` EVERY attached worker is a party, so each
    one gets their OWN thread with the hirer (and the hirer gets one per
    worker). The old single-worker rules must survive unchanged."""

    def setUp(self):
        from decimal import Decimal

        from wallet import services as wallet_services

        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="mw-h", phone="+998900000200", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)

        def _worker(username, phone):
            user = User.objects.create_user(
                username=username, phone=phone, role=Role.WORKER, password="x")
            profile = WorkerProfile.objects.get(user=user)
            profile.daily_rate = Decimal("100000")
            profile.save(update_fields=["daily_rate"])
            wallet_services.top_up(user.wallet, Decimal("100000"))
            return user, profile

        self.a_user, self.worker_a = _worker("mw-a", "+998900000201")
        self.b_user, self.worker_b = _worker("mw-b", "+998900000202")
        self.c_user, self.worker_c = _worker("mw-c", "+998900000203")

        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Move a piano",
            city="Tashkent", days=1, workers_needed=2)
        for profile in (self.worker_a, self.worker_b):
            job_services.apply_to_job(job=self.job, worker_profile=profile)
            self.job = job_services.attach_worker(
                job=self.job, worker_profile=profile)

    def _get_conversation(self, as_user, with_user=None):
        self.client.force_authenticate(as_user)
        params = {"with": with_user.id} if with_user else {}
        return self.client.get(
            reverse("job-conversation", args=[self.job.id]), params)

    def test_both_attached_workers_open_their_own_conversation(self):
        resp_a = self._get_conversation(self.a_user)
        resp_b = self._get_conversation(self.b_user)
        self.assertEqual(resp_a.status_code, 200)
        self.assertEqual(resp_b.status_code, 200)
        self.assertNotEqual(resp_a.data["id"], resp_b.data["id"])
        self.assertEqual(self.job.conversations.count(), 2)

    def test_hirer_opens_one_conversation_per_attached_worker(self):
        resp_a = self._get_conversation(self.hirer_user, self.a_user)
        resp_b = self._get_conversation(self.hirer_user, self.b_user)
        self.assertEqual(resp_a.status_code, 200)
        self.assertEqual(resp_b.status_code, 200)
        self.assertNotEqual(resp_a.data["id"], resp_b.data["id"])

    def test_second_worker_is_not_blocked_by_the_first_attachment(self):
        # Pre-GJ3 the hirer got 403 "This job already has an attached worker"
        # for anyone other than Job.worker (the FIRST assignment).
        self.assertEqual(self.job.worker_id, self.worker_a.id)
        resp = self._get_conversation(self.hirer_user, self.b_user)
        self.assertEqual(resp.status_code, 200)

    def test_each_worker_sees_only_their_own_thread_and_hirer_sees_both(self):
        conv_a = self._get_conversation(self.a_user).data["id"]
        conv_b = self._get_conversation(self.b_user).data["id"]

        self.client.force_authenticate(self.a_user)
        rows = self.client.get(reverse("conversations")).data["results"]
        self.assertEqual([row["id"] for row in rows], [conv_a])

        self.client.force_authenticate(self.b_user)
        rows = self.client.get(reverse("conversations")).data["results"]
        self.assertEqual([row["id"] for row in rows], [conv_b])

        self.client.force_authenticate(self.hirer_user)
        rows = self.client.get(reverse("conversations")).data["results"]
        self.assertEqual({row["id"] for row in rows}, {conv_a, conv_b})

    def test_stranger_cannot_open_a_conversation(self):
        resp = self._get_conversation(self.c_user)
        self.assertEqual(resp.status_code, 403)

    def test_hirer_cannot_chat_with_a_non_applicant_on_a_full_job(self):
        resp = self._get_conversation(self.hirer_user, self.c_user)
        self.assertEqual(resp.status_code, 403)

    def test_hirer_may_still_chat_with_applicants_while_slots_remain(self):
        job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Second crew",
            city="Tashkent", days=1, workers_needed=2)
        job_services.apply_to_job(job=job, worker_profile=self.worker_c)
        # Nobody attached yet -> the pre-attach applicant rule is untouched.
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(
            reverse("job-conversation", args=[job.id]),
            {"with": self.c_user.id})
        self.assertEqual(resp.status_code, 200)


class SingleWorkerConversationRulesTests(APITestCase):
    """Pins the legacy one-worker behaviour that GJ3 must not change."""

    def setUp(self):
        from decimal import Decimal

        from wallet import services as wallet_services

        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="sw-h", phone="+998900000210", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="sw-w", phone="+998900000211", role=Role.WORKER,
            password="x")
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.worker.daily_rate = Decimal("100000")
        self.worker.save(update_fields=["daily_rate"])
        wallet_services.top_up(self.worker_user.wallet, Decimal("100000"))

        self.other_user = User.objects.create_user(
            username="sw-o", phone="+998900000212", role=Role.WORKER,
            password="x")
        self.other = WorkerProfile.objects.get(user=self.other_user)
        self.other.daily_rate = Decimal("100000")
        self.other.save(update_fields=["daily_rate"])
        wallet_services.top_up(self.other_user.wallet, Decimal("100000"))

        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean",
            city="Tashkent", days=1)
        job_services.apply_to_job(job=self.job, worker_profile=self.worker)
        job_services.apply_to_job(job=self.job, worker_profile=self.other)
        self.job = job_services.attach_worker(
            job=self.job, worker_profile=self.worker)

    def test_attached_worker_and_hirer_share_one_conversation(self):
        conv = chat_services.get_or_create_conversation(
            job=self.job, user=self.worker_user)
        same = chat_services.get_or_create_conversation(
            job=self.job, user=self.hirer_user, other_user=self.worker_user)
        self.assertEqual(conv.id, same.id)

    def test_hirer_cannot_open_a_thread_with_a_rejected_applicant(self):
        with self.assertRaises(PermissionError):
            chat_services.get_or_create_conversation(
                job=self.job, user=self.hirer_user,
                other_user=self.other_user)

    def test_hirer_without_with_param_gets_the_only_conversation(self):
        conv = chat_services.get_or_create_conversation(
            job=self.job, user=self.worker_user)
        same = chat_services.get_or_create_conversation(
            job=self.job, user=self.hirer_user)
        self.assertEqual(conv.id, same.id)
