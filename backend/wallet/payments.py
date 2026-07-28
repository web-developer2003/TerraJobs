"""Click / Payme top-up integration points.

This is where real money enters the system. The flow for both providers:

  1. Worker requests a top-up -> we create a TopUp(status=PENDING) and return a
     payment URL the app opens.
  2. The provider calls our callback when the user pays. We verify the callback
     signature, validate the amount, mark the TopUp PAID, and credit the wallet
     via wallet.services.top_up using ``topup-{pk}`` as the idempotency
     `reference` (so duplicate callbacks — even with new transaction ids —
     never double-credit).

The real signature verification and request/response formats differ per
provider — implement them with the official docs or the `paytechuz` library
(https://pay-tech.uz). The functions below define the seams and a safe,
idempotent crediting path; the provider-specific bits are marked TODO.
"""
import base64
import binascii
import hashlib
import hmac
from decimal import Decimal

from django.conf import settings
from django.db import transaction
from django.utils import timezone

from . import services
from .exceptions import AmountMismatch, InvalidTopUpState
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


def verify_click_signature(payload: dict) -> bool:
    """Verify a Click SHOP-API callback `sign_string`.

    Per the Click SHOP-API spec the signature is:

        md5(click_trans_id + service_id + SECRET_KEY + merchant_trans_id
            [+ merchant_prepare_id] + amount + action + sign_time)

    `merchant_prepare_id` participates only in the *complete* (action=1)
    request after a prepare step issued one; it is included whenever the
    provider sent it. Returns False for missing/malformed fields or an unset
    key — the caller answers 403.
    """
    secret = settings.CLICK_SECRET_KEY
    if not secret:
        return False
    try:
        parts = [
            str(payload["click_trans_id"]),
            str(payload["service_id"]),
            secret,
            str(payload["merchant_trans_id"]),
        ]
        prepare_id = payload.get("merchant_prepare_id")
        if prepare_id not in (None, ""):
            parts.append(str(prepare_id))
        parts += [
            str(payload["amount"]),
            str(payload["action"]),
            str(payload["sign_time"]),
        ]
        provided = str(payload["sign_string"])
    except (KeyError, TypeError):
        return False
    expected = hashlib.md5("".join(parts).encode()).hexdigest()
    return hmac.compare_digest(expected, provided.strip().lower())


def verify_payme_signature(auth_header: str) -> bool:
    """Verify a Payme merchant-API request.

    Payme authenticates every merchant-API call with HTTP Basic auth where
    the password is the merchant key (login is conventionally "Paycom").
    Returns False on any missing/malformed header or an unset key — the
    caller answers 403.
    """
    key = settings.PAYME_MERCHANT_KEY
    if not key or not auth_header:
        return False
    scheme, _, encoded = auth_header.partition(" ")
    if scheme.lower() != "basic" or not encoded.strip():
        return False
    try:
        decoded = base64.b64decode(encoded.strip()).decode("utf-8")
    except (binascii.Error, ValueError, UnicodeDecodeError):
        return False
    _login, _, password = decoded.partition(":")
    return hmac.compare_digest(password, key)


@transaction.atomic
def confirm_topup(topup: TopUp, provider_amount: Decimal,
                  transaction_id: str) -> TopUp:
    """Mark a top-up paid and credit the wallet (idempotent, state-checked).

    Call this from the provider's *verified* callback (see topup_callback).

    - The ledger idempotency reference is ``topup-{pk}`` so a provider
      retrying with a NEW transaction id can never double-credit.
    - ``provider_amount`` must equal ``topup.amount`` exactly, else
      AmountMismatch.
    - State machine: only PENDING may become PAID. Replaying the same
      transaction against an already-PAID top-up returns it unchanged;
      a different transaction on a PAID top-up, or any attempt against a
      FAILED/CANCELLED top-up, raises InvalidTopUpState.
    """
    topup = TopUp.objects.select_for_update().get(pk=topup.pk)

    if Decimal(str(provider_amount)) != topup.amount:
        raise AmountMismatch(
            f"Callback amount {provider_amount} does not match "
            f"top-up amount {topup.amount}"
        )

    if topup.status == TopUp.Status.PAID:
        if topup.provider_transaction_id == str(transaction_id):
            return topup  # provider retried the same confirmation: no-op
        raise InvalidTopUpState(
            f"TopUp {topup.pk} is already paid by a different transaction"
        )
    if topup.status != TopUp.Status.PENDING:
        raise InvalidTopUpState(f"Cannot pay a {topup.status} top-up")

    topup.status = TopUp.Status.PAID
    topup.provider_transaction_id = str(transaction_id)
    topup.paid_at = timezone.now()
    topup.save(update_fields=["status", "provider_transaction_id", "paid_at"])

    services.top_up(
        topup.wallet, topup.amount,
        reference=f"topup-{topup.pk}",
        note=f"{topup.provider} top-up",
    )
    return topup
