"""Click / Payme top-up integration points.

This is where real money enters the system. The flow for both providers:

  1. Worker requests a top-up -> we create a TopUp(status=PENDING) and return a
     payment URL the app opens.
  2. The provider calls our callback when the user pays. We verify the callback,
     mark the TopUp PAID, and credit the wallet via wallet.services.top_up using
     the provider transaction id as the idempotency `reference` (so duplicate
     callbacks never double-credit).

The real signature verification and request/response formats differ per
provider — implement them with the official docs or the `paytechuz` library
(https://pay-tech.uz). The functions below define the seams and a safe,
idempotent crediting path; the provider-specific bits are marked TODO.
"""
from decimal import Decimal

from django.conf import settings
from django.utils import timezone

from . import services
from .models import TopUp


def create_topup(*, wallet, amount: Decimal, provider: str) -> dict:
    """Create a pending top-up and return what the app needs to start payment."""
    topup = TopUp.objects.create(
        wallet=wallet, amount=amount, provider=provider,
        status=TopUp.Status.PENDING,
    )
    payment_url = _build_payment_url(topup)
    return {"topup_id": topup.id, "payment_url": payment_url,
            "status": topup.status}


def _build_payment_url(topup: TopUp) -> str:
    """Build the provider checkout URL.

    TODO(phase 2): use real merchant IDs and the provider's URL scheme.
    Click:  https://my.click.uz/services/pay?...&amount=...&transaction_param=<topup.id>
    Payme:  https://checkout.paycom.uz/<base64(m=<merchant>;ac.topup_id=<id>;a=<amount*100>)>
    """
    base = getattr(settings, "PAYMENT_RETURN_BASE", "https://example.com")
    return f"{base}/pay/{topup.provider}/{topup.id}/"


def confirm_topup(*, provider_transaction_id: str, topup_id=None,
                  amount=None) -> TopUp:
    """Mark a top-up paid and credit the wallet (idempotent).

    Call this from the provider's verified callback. Crediting uses
    `provider_transaction_id` as the ledger reference, so the wallet is credited
    exactly once even if the provider retries the callback.
    """
    topup = TopUp.objects.get(pk=topup_id) if topup_id else \
        TopUp.objects.get(provider_transaction_id=provider_transaction_id)

    if topup.status != TopUp.Status.PAID:
        topup.status = TopUp.Status.PAID
        topup.provider_transaction_id = provider_transaction_id
        topup.paid_at = timezone.now()
        topup.save(update_fields=["status", "provider_transaction_id", "paid_at"])

    services.top_up(
        topup.wallet, topup.amount,
        reference=f"topup-{provider_transaction_id}",
        note=f"{topup.provider} top-up",
    )
    return topup
