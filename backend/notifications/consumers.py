"""Per-user websocket for real-time notifications & live job updates.

Connect to:  ws://<host>/ws/user/?token=<JWT access token>

Every authenticated user joins their own group `user_<id>`. Whenever the
backend creates a notification (see notifications.services.push), it fans the
payload out to that group, so the app learns about offers / accepts / declines /
messages / confirmations the instant they happen — no polling lag.

The socket is one-way (server -> client) for now; the client doesn't send
anything. Heartbeat pings from the client are accepted and ignored.
"""
import json

from channels.generic.websocket import AsyncWebsocketConsumer


class UserConsumer(AsyncWebsocketConsumer):
    async def connect(self):
        self.user = self.scope.get("user")
        if self.user is None or not self.user.is_authenticated:
            await self.close(code=4401)
            return
        self.group_name = f"user_{self.user.id}"
        await self.channel_layer.group_add(self.group_name, self.channel_name)
        await self.accept()
        # Tell the client it's live (handy for the UI to flip an indicator).
        await self.send(text_data=json.dumps({"type": "connected"}))

    async def disconnect(self, code):
        if hasattr(self, "group_name"):
            await self.channel_layer.group_discard(
                self.group_name, self.channel_name
            )

    async def receive(self, text_data=None, bytes_data=None):
        # Client only sends keepalive pings; reply with a pong, ignore the rest.
        try:
            payload = json.loads(text_data or "{}")
        except json.JSONDecodeError:
            return
        if payload.get("type") == "ping":
            await self.send(text_data=json.dumps({"type": "pong"}))

    # --- channel-layer event handlers -----------------------------------
    async def notify_event(self, event):
        """Fan-out handler invoked by group_send(type='notify.event')."""
        await self.send(text_data=json.dumps(event["payload"]))
