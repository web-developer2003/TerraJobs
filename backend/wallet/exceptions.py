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
