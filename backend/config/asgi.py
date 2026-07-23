"""ASGI config — HTTP via Django, websockets via Channels."""
import os

from django.core.asgi import get_asgi_application

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")

# Initialise Django before importing anything that touches models.
django_asgi_app = get_asgi_application()

from channels.routing import ProtocolTypeRouter, URLRouter  # noqa: E402
from channels.security.websocket import OriginValidator  # noqa: E402
from django.conf import settings  # noqa: E402

from chat.middleware import JWTAuthMiddleware  # noqa: E402
from chat.routing import websocket_urlpatterns as chat_ws_patterns  # noqa: E402
from notifications.routing import (  # noqa: E402
    websocket_urlpatterns as notifications_ws_patterns,
)

# All websocket routes share the same JWT auth middleware.
websocket_urlpatterns = chat_ws_patterns + notifications_ws_patterns


class MobileFriendlyOriginValidator(OriginValidator):
    """Origin validation that permits native mobile clients.

    The Flutter app's native WebSocket sends NO `Origin` header, so the stock
    AllowedHostsOriginValidator rejects every mobile connection in production
    (where ALLOWED_HOSTS does not contain '*') — this is what broke chat.
    Authentication is enforced by JWTAuthMiddleware + the consumers (a valid
    `?token=` is required and the JWT cannot be obtained cross-origin by a
    browser), so a missing Origin is safe to allow. Browser clients that DO
    send an Origin are still validated against ALLOWED_HOSTS.
    """

    def __init__(self, application):
        super().__init__(application, [])

    def valid_origin(self, parsed_origin):
        if parsed_origin is None:
            return True  # native app; the JWT token is the real gate
        # Read ALLOWED_HOSTS at call time so overrides/reloads are honoured.
        self.allowed_origins = settings.ALLOWED_HOSTS
        return super().valid_origin(parsed_origin)


def build_ws_application():
    """Build the websocket ASGI app.

    Extracted into a function so tests can construct it under
    `override_settings(ALLOWED_HOSTS=...)`.
    """
    return MobileFriendlyOriginValidator(
        JWTAuthMiddleware(URLRouter(websocket_urlpatterns))
    )


application = ProtocolTypeRouter(
    {
        "http": django_asgi_app,
        "websocket": build_ws_application(),
    }
)
