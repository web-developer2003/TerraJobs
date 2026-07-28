"""Wallet-specific exceptions."""


class WalletError(Exception):
    """Base class for all wallet errors."""


class InvalidAmount(WalletError):
    """Raised when an amount is non-positive or otherwise malformed."""


class InsufficientFunds(WalletError):
    """Raised when an operation would drive a balance negative."""


class DuplicateOperation(WalletError):
    """Raised internally when an idempotency reference is reused with a
    different amount/type (a programming error, not a retry)."""


class AmountMismatch(WalletError):
    """Raised when a provider callback's amount doesn't match the TopUp."""


class InvalidTopUpState(WalletError):
    """Raised when a callback attempts an illegal TopUp state transition
    (e.g. resurrecting a FAILED/CANCELLED top-up, or re-paying a PAID one
    with a different provider transaction)."""
