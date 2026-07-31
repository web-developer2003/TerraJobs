"""Issue and email 6-digit account-verification codes.

Shared by registration and the resend endpoint so the code/expiry/cooldown
rules live in exactly one place.
"""
import logging
import secrets

from django.conf import settings
from django.core.mail import send_mail
from django.utils import timezone

from .models import EmailVerification

logger = logging.getLogger(__name__)


def _generate_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def issue_code(user) -> EmailVerification:
    """Create or refresh the user's verification code, reset attempts, email it.

    Never raises on a mail-send failure — the account already exists and the
    user can request a resend; we just log it.
    """
    now = timezone.now()
    code = _generate_code()
    ev, _ = EmailVerification.objects.update_or_create(
        user=user,
        defaults={
            "code": code,
            "expires_at": now + EmailVerification.CODE_TTL,
            "last_sent_at": now,
            "attempts": 0,
        },
    )
    try:
        send_mail(
            subject="TerraJobs — tasdiqlash kodi",
            message=(
                f"Sizning tasdiqlash kodingiz: {code}\n\n"
                "Kod 10 daqiqa amal qiladi. Agar bu so'rovni siz yubormagan "
                "bo'lsangiz, e'tibor bermang."
            ),
            from_email=settings.DEFAULT_FROM_EMAIL,
            recipient_list=[user.email],
            fail_silently=False,
        )
    except Exception:  # noqa: BLE001 — transient SMTP issues must not 500 register
        logger.exception("Failed to send verification email to %s", user.email)
    return ev
