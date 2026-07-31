"""Wallet persistence: the worker's commission wallet and its audit ledger.

The wallet stores two cached balances (available, reserved) for fast reads.
Every change is recorded as an immutable LedgerEntry with a snapshot of the
balances *after* the operation, so the ledger is a complete, replayable audit
trail. Balance math lives in ledger_math.py; mutations go through services.py.
"""
from decimal import Decimal

from django.conf import settings
from django.db import models

from . import ledger_math


class Wallet(models.Model):
    user = models.OneToOneField(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="wallet",
    )
    available = models.DecimalField(max_digits=14, decimal_places=2, default=0)
    reserved = models.DecimalField(max_digits=14, decimal_places=2, default=0)
    currency = models.CharField(max_length=3, default="UZS")
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    @property
    def total(self) -> Decimal:
        return self.available + self.reserved

    @property
    def meets_minimum(self) -> bool:
        """Whether the wallet has the minimum balance required to take jobs."""
        minimum = Decimal(settings.TERRAJOBS["MIN_WALLET_BALANCE"])
        return self.total >= minimum

    def __str__(self) -> str:
        return f"Wallet({self.user.phone}): {self.available} avail / {self.reserved} reserved"


class LedgerEntry(models.Model):
    """Immutable record of one wallet operation."""

    class Type(models.TextChoices):
        TOPUP = ledger_math.TOPUP, "Top-up"
        RESERVE = ledger_math.RESERVE, "Reserve commission"
        CAPTURE = ledger_math.CAPTURE, "Capture commission"
        RELEASE = ledger_math.RELEASE, "Release commission"
        REFUND = ledger_math.REFUND, "Refund"
        ADJUSTMENT = ledger_math.ADJUSTMENT, "Admin adjustment"

    wallet = models.ForeignKey(
        Wallet, on_delete=models.CASCADE, related_name="entries"
    )
    entry_type = models.CharField(max_length=12, choices=Type.choices)
    # Always stored as the signed/unsigned value passed to ledger_math.
    amount = models.DecimalField(max_digits=14, decimal_places=2)
    # Balance snapshot AFTER this entry was applied.
    available_after = models.DecimalField(max_digits=14, decimal_places=2)
    reserved_after = models.DecimalField(max_digits=14, decimal_places=2)
    # Optional link to the job this entry concerns.
    job = models.ForeignKey(
        "jobs.Job",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="ledger_entries",
    )
    # Idempotency key: a top-up callback or job action can be retried safely.
    reference = models.CharField(
        max_length=128, blank=True, null=True, unique=True
    )
    note = models.CharField(max_length=255, blank=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="+",
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at", "-id"]
        verbose_name_plural = "ledger entries"

    def __str__(self) -> str:
        return f"{self.entry_type} {self.amount} ({self.wallet.user.phone})"


class TopUp(models.Model):
    """A worker's request to add money to their wallet via Click/Payme.

    This model tracks the lifecycle so the wallet is only credited once the
    provider confirms payment; the ledger idempotency reference is keyed on
    the TopUp pk (see wallet.payments.confirm_topup).
    """

    class Status(models.TextChoices):
        PENDING = "pending", "Pending"
        PAID = "paid", "Paid"
        FAILED = "failed", "Failed"
        CANCELLED = "cancelled", "Cancelled"

    class Provider(models.TextChoices):
        CLICK = "click", "Click"
        PAYME = "payme", "Payme"
        MANUAL = "manual", "Manual / Admin"

    wallet = models.ForeignKey(
        Wallet, on_delete=models.CASCADE, related_name="topups"
    )
    amount = models.DecimalField(max_digits=14, decimal_places=2)
    provider = models.CharField(max_length=10, choices=Provider.choices)
    status = models.CharField(
        max_length=10, choices=Status.choices, default=Status.PENDING
    )
    provider_transaction_id = models.CharField(max_length=128, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    paid_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        constraints = [
            # A provider transaction may confirm at most one top-up. Blank
            # ids (top-ups still awaiting the provider) are exempt.
            models.UniqueConstraint(
                fields=["provider", "provider_transaction_id"],
                condition=~models.Q(provider_transaction_id=""),
                name="topup_unique_provider_txn",
            ),
        ]

    def __str__(self) -> str:
        return f"TopUp {self.amount} via {self.provider} [{self.status}]"
