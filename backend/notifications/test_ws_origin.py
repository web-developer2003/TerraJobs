"""Regression: native mobile websocket clients send no `Origin` header.

Under production ALLOWED_HOSTS (which does not contain '*'), the stock
AllowedHostsOriginValidator rejects every such connection (WSREJECT), which
broke chat/notifications in production. Auth is enforced by the JWT `?token=`,
so a missing Origin must be allowed.
"""
from channels.db import database_sync_to_async
from channels.testing import WebsocketCommunicator
from django.contrib.auth import get_user_model
from django.test import TestCase, override_settings
from rest_framework_simplejwt.tokens import AccessToken

from config.asgi import build_ws_application


class WebsocketOriginTests(TestCase):
    async def test_native_client_without_origin_header_connects(self):
        User = get_user_model()
        user = await database_sync_to_async(User.objects.create_user)(
            username="+998900000200",
            phone="+998900000200",
            role="hirer",
            password="x",
        )
        token = await database_sync_to_async(
            lambda: str(AccessToken.for_user(user))
        )()

        # Production-like: ALLOWED_HOSTS without '*'.
        with override_settings(
            ALLOWED_HOSTS=["api-handsman.devarkdev.uz", "localhost"]
        ):
            app = build_ws_application()
            comm = WebsocketCommunicator(app, f"/ws/user/?token={token}")
            # WebsocketCommunicator sends no Origin header -> mimics the Flutter
            # native WebSocket client.
            connected, _ = await comm.connect()
            self.assertTrue(
                connected,
                "native client (no Origin header) must be able to connect",
            )
            await comm.disconnect()
