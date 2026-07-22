"""Websocket consumer for real-time chat (Django Channels, Phase 4).

Connect to:  ws://<host>/ws/chat/<conversation_id>/?token=<JWT access token>

On connect we verify the user is a participant, then join the conversation's
group. Messages sent over the socket are persisted via the same chat service the
REST API uses, then broadcast to everyone in the conversation.

Two frame types go out on this socket:
  * the message itself (``chat.message`` -> the serialized message dict), and
  * ``messages_read`` read receipts (Phase G / G1), so the SENDER sees when
    the other side has read what they sent. Both read paths emit it: this
    consumer's mark-read, and the REST GET's conversation-wide mark-read
    (``chat.services.mark_conversation_read``).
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
            frame = await self._mark_message_read(event["message"]["id"])
            # Only broadcast when this call actually flipped something, so a
            # receipt can never re-mark or echo into a loop.
            if frame:
                await self.channel_layer.group_send(
                    self.group_name,
                    {"type": "messages.read", "payload": frame},
                )

    async def messages_read(self, event):
        """Relay a read receipt (Phase G / G1) to this client.

        Purely a relay: it touches no rows, so receiving it can never trigger
        another mark-read and the frame cannot ping-pong around the group.
        """
        await self.send(text_data=json.dumps(event["payload"]))

    # --- db helpers (run in a thread) -----------------------------------
    @sync_to_async
    def _is_participant(self):
        from .models import Conversation
        return Conversation.objects.filter(
            pk=self.conversation_id, participants=self.user
        ).exists()

    @sync_to_async
    def _mark_message_read(self, message_id):
        """Flip one message to read for this user.

        Returns the ``messages_read`` frame to broadcast, or ``None`` when the
        message was already read / isn't ours to mark (so the caller stays
        silent instead of emitting an empty receipt).
        """
        from django.utils import timezone
        from . import services
        from .models import Message

        unread = Message.objects.filter(
            id=message_id,
            conversation_id=self.conversation_id,
            read_at__isnull=True,
        ).exclude(sender=self.user)
        message_ids = list(unread.values_list("id", flat=True))
        if not message_ids:
            return None
        read_at = timezone.now()
        Message.objects.filter(id__in=message_ids).update(read_at=read_at)
        return services.messages_read_frame(
            conversation_id=self.conversation_id, reader_id=self.user.id,
            message_ids=message_ids, read_at=read_at,
        )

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
