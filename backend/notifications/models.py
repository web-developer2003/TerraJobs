from django.conf import settings
from django.db import models


class DeviceToken(models.Model):
    """An FCM device token for push notifications (one per device)."""

    class Platform(models.TextChoices):
        ANDROID = "android", "Android"
        IOS = "ios", "iOS"

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="device_tokens",
    )
    token = models.CharField(max_length=255, unique=True)
    platform = models.CharField(max_length=10, choices=Platform.choices)
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    last_seen_at = models.DateTimeField(auto_now=True)

    def __str__(self) -> str:
        return f"{self.platform} token for {self.user.phone}"


class Notification(models.Model):
    """A persisted in-app notification (also mirrored to push)."""

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="notifications",
    )
    title = models.CharField(max_length=120)
    body = models.CharField(max_length=255)
    data = models.JSONField(default=dict, blank=True)
    read_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["user", "read_at"], name="notif_user_readat_idx"),
        ]

    def __str__(self) -> str:
        return f"{self.title} -> {self.user.phone}"


class NotificationPreference(models.Model):
    """Per-user, per-category push mute switches (Phase F / GB2).

    The three booleans map 1:1 onto the client's three Android notification
    channels (``services._channel_for_kind`` -> "chat" | "offers" |
    "job_status"), so a category name is exactly a field name here. All
    default True: a user with no preferences row behaves as fully opted-in.

    Muting a category suppresses ONLY the OS-level FCM push for that
    recipient. The in-app ``Notification`` row and the ``ws/user/`` broadcast
    still fire, so notification history and the unread badge stay intact —
    the switch governs the OS push alone.
    """

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="notification_preference",
    )
    chat = models.BooleanField(default=True)
    offers = models.BooleanField(default=True)
    job_status = models.BooleanField(default=True)

    @classmethod
    def load(cls, user):
        """Return this user's preferences row, creating a defaults-all-True
        one on first access. Idempotent: calling it repeatedly returns the
        same singleton row (OneToOne on the user)."""
        pref, _ = cls.objects.get_or_create(user=user)
        return pref

    def __str__(self) -> str:
        return f"NotificationPreference for {self.user.phone}"
