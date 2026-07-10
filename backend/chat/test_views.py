import asyncio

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
