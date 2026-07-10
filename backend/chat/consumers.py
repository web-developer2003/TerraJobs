"""Websocket consumer for real-time chat (Django Channels, Phase 4).

Connect to:  ws://<host>/ws/chat/<conversation_id>/?token=<JWT access token>

On connect we verify the user is a participant, then join the conversation's
group. Messages sent over the socket are persisted via the same chat service the
REST API uses, then broadcast to everyone in the conversation.
"""
import json

from asgiref.sync import sync_to_async
from channels.generic.websocket import AsyncWebsocketConsumer


class ChatConsumer(AsyncWebsocketConsumer):
    async def connect(self):
        self.user = self.scope.get("user")
        self.conversation_id = self.scope["url_route"]["kwargs"]["conversation_id"]
        self.group_name = f"chat_{self.conversation_id}"

        if self.user is None or not self.user.is_authenticated:
            await self.close(code=4401)
            return
        if not await self._is_participant():
            await self.close(code=4403)
            return

        await self.channel_layer.group_add(self.group_name, self.channel_name)
        await self.accept()

    async def disconnect(self, code):
        if hasattr(self, "group_name"):
            await self.channel_layer.group_discard(
                self.group_name, self.channel_name
            )

    async def receive(self, text_data=None, bytes_data=None):
        try:
            payload = json.loads(text_data or "{}")
        except json.JSONDecodeError:
            return
        text = (payload.get("text") or "").strip()
        if not text:
            return

        message = await self._save_message(text)
        await self.channel_layer.group_send(
            self.group_name,
            {
                "type": "chat.message",
                "message": {
                    "id": message.id,
                    "conversation": self.conversation_id,
                    "sender": self.user.id,
                    "text": message.text,
                    "created_at": message.created_at.isoformat(),
                },
            },
        )

    async def chat_message(self, event):
        await self.send(text_data=json.dumps(event["message"]))
        # A recipient's conversation socket is only connected while their
        # ChatScreen is open, so a message delivered here is being read right
        # now. Mark it read server-side so the C16 chat badge doesn't count
        # messages the user is actively viewing (the REST GET only marks the
        # ones present when the screen first opened).
        if event["message"]["sender"] != self.user.id:
            await self._mark_message_read(event["message"]["id"])

    # --- db helpers (run in a thread) -----------------------------------
    @sync_to_async
    def _is_participant(self):
        from .models import Conversation
        return Conversation.objects.filter(
            pk=self.conversation_id, participants=self.user
        ).exists()

    @sync_to_async
    def _mark_message_read(self, message_id):
        from django.utils import timezone
        from .models import Message
        Message.objects.filter(
            id=message_id,
            conversation_id=self.conversation_id,
            read_at__isnull=True,
        ).exclude(sender=self.user).update(read_at=timezone.now())

    @sync_to_async
    def _save_message(self, text):
        from .models import Conversation
        from . import services
        from notifications.services import notify_new_message

        conversation = Conversation.objects.get(pk=self.conversation_id)
        message = services.post_message(
            conversation=conversation, sender=self.user, text=text
        )
        notify_new_message(message)
        return message
