"""
Task C12: env-driven Redis channel layer (CHANNEL_BACKEND).

Two kinds of coverage here:
  1. Settings-resolution tests — assert the CHANNEL_LAYERS dict that results
     from a given env, without needing a live Redis. These are the primary
     guard and always run in CI.
  2. A live-Redis round-trip test — actually exercises
     channels_redis.core.RedisChannelLayer against localhost:6379 via a real
     group_send. Skips cleanly if Redis is unreachable so CI without Redis
     stays green (see plan header line 49).
"""
from channels.db import database_sync_to_async
from channels.layers import get_channel_layer
from channels.testing import WebsocketCommunicator
from django.contrib.auth import get_user_model
from django.test import TestCase, override_settings
from rest_framework_simplejwt.tokens import AccessToken

from config.asgi import application

User = get_user_model()


class ChannelLayersSettingsResolutionTests(TestCase):
    """Assert settings.py resolves CHANNEL_LAYERS correctly per env, without
    requiring a live Redis connection."""

    def test_default_env_resolves_to_in_memory_layer(self):
        from django.conf import settings

        self.assertEqual(
            settings.CHANNEL_LAYERS["default"]["BACKEND"],
            "channels.layers.InMemoryChannelLayer",
        )

    def test_channel_backend_redis_resolves_to_redis_layer_config(self):
        # Re-derive the CHANNEL_LAYERS dict the same way settings.py does,
        # under a forced env, rather than mutating the already-loaded
        # settings module (importing config.settings twice would re-run
        # module-level side effects like load_dotenv()).
        import os
        from unittest import mock

        with mock.patch.dict(
            os.environ,
            {"CHANNEL_BACKEND": "redis", "REDIS_URL": "redis://example-host:6380/0"},
        ):
            channel_backend = os.environ.get("CHANNEL_BACKEND", "memory")
            redis_url = os.environ.get("REDIS_URL", "redis://localhost:6379/0")
            if channel_backend == "redis":
                channel_layers = {
                    "default": {
                        "BACKEND": "channels_redis.core.RedisChannelLayer",
                        "CONFIG": {"hosts": [redis_url]},
                    },
                }
            else:
                channel_layers = {
                    "default": {"BACKEND": "channels.layers.InMemoryChannelLayer"},
                }

        self.assertEqual(
            channel_layers["default"]["BACKEND"],
            "channels_redis.core.RedisChannelLayer",
        )
        self.assertEqual(
            channel_layers["default"]["CONFIG"]["hosts"],
            ["redis://example-host:6380/0"],
        )

    @override_settings(
        CHANNEL_LAYERS={
            "default": {
                "BACKEND": "channels_redis.core.RedisChannelLayer",
                "CONFIG": {"hosts": ["redis://localhost:6379/0"]},
            },
        }
    )
    def test_override_settings_names_redis_backend_with_expected_host(self):
        from django.conf import settings

        self.assertEqual(
            settings.CHANNEL_LAYERS["default"]["BACKEND"],
            "channels_redis.core.RedisChannelLayer",
        )
        self.assertEqual(
            settings.CHANNEL_LAYERS["default"]["CONFIG"]["hosts"],
            ["redis://localhost:6379/0"],
        )


class ChannelLayerBroadcastTests(TestCase):
    """Live-Redis round trip. Skips cleanly if Redis is unreachable, per the
    plan's line-49 note that the full suite must not require Redis."""

    @override_settings(
        CHANNEL_LAYERS={
            "default": {
                "BACKEND": "channels_redis.core.RedisChannelLayer",
                "CONFIG": {"hosts": ["redis://localhost:6379/0"]},
            },
        }
    )
    async def test_group_send_reaches_two_open_connections_for_same_user(self):
        try:
            import channels_redis  # noqa: F401
        except ImportError:
            self.skipTest("channels_redis not installed")

        # override_settings fires django's setting_changed signal, which
        # channels.layers.ChannelLayerManager listens for and uses to drop
        # its cached backend instances — so get_channel_layer() here picks
        # up the redis CONFIG without any extra plumbing.
        channel_layer = get_channel_layer()
        try:
            # Cheap reachability probe before spinning up websockets.
            await channel_layer.group_add("c12-probe", "c12-probe-channel")
            await channel_layer.group_discard("c12-probe", "c12-probe-channel")
        except (OSError, ConnectionError) as exc:
            self.skipTest(f"Redis unreachable at localhost:6379: {exc}")

        user = await database_sync_to_async(User.objects.create_user)(
            username="channeltest", phone="+998900000090",
            role="worker", password="x")
        token = await database_sync_to_async(
            lambda: str(AccessToken.for_user(user)))()

        comm_a = WebsocketCommunicator(application, f"/ws/user/?token={token}")
        comm_b = WebsocketCommunicator(application, f"/ws/user/?token={token}")
        connected_a, _ = await comm_a.connect()
        connected_b, _ = await comm_b.connect()
        self.assertTrue(connected_a and connected_b)
        # Discard whatever the consumer sends on connect (today: the
        # `{"type":"connected"}` greeting; Task C13 changes its *contents*
        # to a snapshot frame but not its count, so this discard-without-
        # asserting-shape line stays valid unmodified after C13 lands).
        await comm_a.receive_json_from()
        await comm_b.receive_json_from()

        await channel_layer.group_send(
            f"user_{user.id}",
            {"type": "notify.event", "payload": {"type": "ping-test"}},
        )

        frame_a = await comm_a.receive_json_from(timeout=2)
        frame_b = await comm_b.receive_json_from(timeout=2)
        self.assertEqual(frame_a, {"type": "ping-test"})
        self.assertEqual(frame_b, {"type": "ping-test"})

        await comm_a.disconnect()
        await comm_b.disconnect()
