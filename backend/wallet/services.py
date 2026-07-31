"""Wallet service layer.

All wallet mutations MUST go through these functions. Each one:
  1. locks the wallet row (select_for_update) for concurrency safety,
  2. computes the new balances via the pure ledger_math module,
  3. persists the new cached balances and an immutable LedgerEntry,
  4. is idempotent when a `reference` is supplied (safe to retry).

Nothing here mutates balances by hand — ledger_math is the only place the
arithmetic and its validation live.
"""
from decimal import Decimal

from django.conf import settings
from django.db import IntegrityError, transaction

from . import ledger_math
from .exceptions import DuplicateOperation, InsufficientFunds, InvalidAmount
from .models import LedgerEntry, Wallet


# --- configuration helpers ---------------------------------------------
def min_balance() -> Decimal:
    return Decimal(settings.TERRAJOBS["MIN_WALLET_BALANCE"])


def commission_rate_for(worker_profile) -> Decimal:
    """Loyal workers (>= threshold completed jobs) pay the lower rate."""
    cfg = settings.TERRAJOBS
    if worker_profile.jobs_completed >= cfg["LOYAL_THRESHOLD_JOBS"]:
        return Decimal(cfg["COMMISSION_RATE_LOYAL"])
    return Decimal(cfg["COMMISSION_RATE_DEFAULT"])


def commission_for_job(daily_rate, days, worker_profile) -> Decimal:
    rate = commission_rate_for(worker_profile)
    return ledger_math.commission_for(daily_rate, days, rate)


# --- core mutation ------------------------------------------------------
def _existing_entry(reference, op_type, amount):
    """Return the already-recorded entry for `reference`, or None.

    Raises DuplicateOperation when the reference exists with different
    parameters (a programming error, not a benign retry).
    """
    existing = LedgerEntry.objects.filter(reference=reference).first()
    if existing is None:
        return None
    if (existing.entry_type != op_type
            or existing.amount != Decimal(str(amount))):
        raise DuplicateOperation(
            f"reference {reference!r} reused with different params"
        )
    return existing


def _apply(wallet_id, op_type, amount, *, job=None, reference=None,
           note="", created_by=None) -> LedgerEntry:
    """Lock, validate, persist. Returns the created (or existing) LedgerEntry."""
    with transaction.atomic():
        # Idempotency fast path: skip the wallet lock for obvious retries.
        # NOT sufficient alone — a concurrent request can commit the same
        # reference after this check, so it is re-checked under the wallet
        # lock below, and the unique index on LedgerEntry.reference is the
        # final arbiter (IntegrityError handling at the insert).
        if reference:
            existing = _existing_entry(reference, op_type, amount)
            if existing:
                return existing

        wallet = Wallet.objects.select_for_update().get(pk=wallet_id)

        # Re-check now that we hold the wallet lock: a concurrent
        # transaction may have committed this reference between the
        # unlocked check above and acquiring the lock.
        if reference:
            existing = _existing_entry(reference, op_type, amount)
            if existing:
                return existing

        current = ledger_math.Balances(wallet.available, wallet.reserved)

        try:
            new = ledger_math.apply_operation(current, op_type, amount)
        except ledger_math.LedgerMathError as exc:
            # Translate the most common case to a clearer domain error.
            msg = str(exc)
            if "available" in msg or "reserved" in msg:
                raise InsufficientFunds(msg) from exc
            raise InvalidAmount(msg) from exc

        wallet.available = new.available
        wallet.reserved = new.reserved

        try:
            # Savepoint: on a unique-reference collision the balance write
            # must roll back with the failed insert, and the connection must
            # stay usable for the recovery query below.
            with transaction.atomic():
                wallet.save(
                    update_fields=["available", "reserved", "updated_at"])
                return LedgerEntry.objects.create(
                    wallet=wallet,
                    entry_type=op_type,
                    amount=Decimal(str(amount)),
                    available_after=new.available,
                    reserved_after=new.reserved,
                    job=job,
                    reference=reference or None,
                    note=note,
                    created_by=created_by,
                )
        except IntegrityError:
            # Lost the race on the unique `reference` index: return the
            # entry the winning transaction created.
            if reference:
                existing = _existing_entry(reference, op_type, amount)
                if existing:
                    return existing
            raise


# --- public operations --------------------------------------------------
def top_up(wallet, amount, *, reference=None, note="", created_by=None):
    """Credit the wallet (called after Click/Payme confirms a payment)."""
    return _apply(wallet.pk, ledger_math.TOPUP, amount,
                  reference=reference, note=note, created_by=created_by)


def reserve_commission(wallet, amount, *, job, reference=None):
    """Hold commission when a worker is attached to a job."""
    return _apply(wallet.pk, ledger_math.RESERVE, amount,
                  job=job, reference=reference,
                  note=f"Reserve commission for job #{getattr(job, 'pk', '?')}")


def capture_commission(wallet, amount, *, job, reference=None):
    """Keep commission as platform revenue once work is confirmed."""
    return _apply(wallet.pk, ledger_math.CAPTURE, amount,
                  job=job, reference=reference,
                  note=f"Capture commission for job #{getattr(job, 'pk', '?')}")


def release_commission(wallet, amount, *, job, reference=None):
    """Return held commission to available (job cancelled / day not worked)."""
    return _apply(wallet.pk, ledger_math.RELEASE, amount,
                  job=job, reference=reference,
                  note=f"Release commission for job #{getattr(job, 'pk', '?')}")


def refund(wallet, amount, *, reference=None, note="", created_by=None):
    """Pay unused available balance back out to the worker."""
    return _apply(wallet.pk, ledger_math.REFUND, amount,
                  reference=reference, note=note, created_by=created_by)


def adjust(wallet, signed_amount, *, note="", created_by=None, reference=None):
    """Admin correction against available balance (may be negative)."""
    return _apply(wallet.pk, ledger_math.ADJUSTMENT, signed_amount,
                  reference=reference, note=note, created_by=created_by)


# --- eligibility --------------------------------------------------------
def can_accept_job(worker_profile, commission_amount):
    """Return (ok: bool, reason: str). Checks every gate for taking a job.

    NOTE: myID verification is intentionally NOT enforced here. The MyIDVerification
    model still exists and the verified status is exposed on profiles as a trust
    signal, but it is not a hard gate for applying to or being attached to a job.

    The MIN_WALLET_BALANCE floor is also NOT enforced for now. The `meets_minimum`
    property still exists and is surfaced via the API (handy for a "top up" CTA in
    the UI), but workers can apply/be attached as long as they have enough
    available balance to cover the commission itself.
    """
    user = worker_profile.user
    if worker_profile.is_blocked:
        return False, worker_profile.blocked_reason or "Worker is blocked"

    wallet = getattr(user, "wallet", None)
    if wallet is None:
        return False, "Worker has no wallet"
    if Decimal(str(commission_amount)) > wallet.available:
        return False, (
            f"Insufficient available balance for commission "
            f"({wallet.available} < {commission_amount})"
        )
    return True, ""
