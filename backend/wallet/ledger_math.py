"""Pure, framework-free wallet arithmetic.

This module deliberately has NO Django imports. It is the single source of
truth for how a wallet's (available, reserved) balances change under each
operation, and it is unit-tested in isolation (see tests/test_ledger_math.py).
The Django service layer (services.py) calls into this and is responsible only
for persistence, locking, and writing the audit ledger.

A wallet has two buckets, both in UZS, both always >= 0:

    available  - money the worker has topped up and can use to back the
                 commission on new jobs (or withdraw).
    reserved   - commission held against jobs the worker has accepted but
                 not yet completed.

    total = available + reserved

Operations
----------
TOPUP      +available                      (worker adds money via Click/Payme)
RESERVE    available -> reserved            (worker accepts a job)
CAPTURE    -reserved                        (job confirmed; platform keeps it)
RELEASE    reserved -> available            (job cancelled before completion)
REFUND     -available                       (worker withdraws unused balance)
ADJUSTMENT +/- available (signed)           (admin correction)
"""
from dataclasses import dataclass
from decimal import Decimal

# Operation type constants (kept as plain strings so they match the Django
# model's choices without importing it).
TOPUP = "topup"
RESERVE = "reserve"
CAPTURE = "capture"
RELEASE = "release"
REFUND = "refund"
ADJUSTMENT = "adjustment"

ZERO = Decimal("0")


class LedgerMathError(Exception):
    """Invalid operation against the given balances."""


@dataclass(frozen=True)
class Balances:
    available: Decimal
    reserved: Decimal

    @property
    def total(self) -> Decimal:
        return self.available + self.reserved


def _d(value) -> Decimal:
    """Coerce to Decimal without floating-point surprises."""
    if isinstance(value, Decimal):
        return value
    return Decimal(str(value))


def apply_operation(balances: Balances, op_type: str, amount) -> Balances:
    """Return new Balances after applying `op_type` of `amount`.

    Raises LedgerMathError if the operation is invalid (e.g. reserving more
    than is available, or any result going negative). Pure and side-effect
    free: it does not mutate `balances`.
    """
    amount = _d(amount)
    available, reserved = balances.available, balances.reserved

    if op_type == ADJUSTMENT:
        # Signed correction against available. May be negative.
        new_available = available + amount
        if new_available < ZERO:
            raise LedgerMathError("Adjustment would make available balance negative")
        return Balances(new_available, reserved)

    if amount <= ZERO:
        raise LedgerMathError(f"Amount must be positive, got {amount}")

    if op_type == TOPUP:
        return Balances(available + amount, reserved)

    if op_type == RESERVE:
        if amount > available:
            raise LedgerMathError(
                f"Cannot reserve {amount}: only {available} available"
            )
        return Balances(available - amount, reserved + amount)

    if op_type == CAPTURE:
        if amount > reserved:
            raise LedgerMathError(
                f"Cannot capture {amount}: only {reserved} reserved"
            )
        return Balances(available, reserved - amount)

    if op_type == RELEASE:
        if amount > reserved:
            raise LedgerMathError(
                f"Cannot release {amount}: only {reserved} reserved"
            )
        return Balances(available + amount, reserved - amount)

    if op_type == REFUND:
        if amount > available:
            raise LedgerMathError(
                f"Cannot refund {amount}: only {available} available"
            )
        return Balances(available - amount, reserved)

    raise LedgerMathError(f"Unknown operation type: {op_type!r}")


def commission_for(daily_rate, days: int, rate) -> Decimal:
    """Total commission for a job = daily_rate * days * rate, rounded to whole
    so'm (UZS has no minor unit in everyday use)."""
    from decimal import ROUND_HALF_UP

    total = _d(daily_rate) * Decimal(int(days)) * _d(rate)
    return total.quantize(Decimal("1"), rounding=ROUND_HALF_UP)
