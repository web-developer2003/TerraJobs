from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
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
