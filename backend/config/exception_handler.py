"""Project-wide DRF exception handler.

Domain exceptions raised by the wallet and jobs service layers are mapped to
meaningful 4xx responses with the same ``{"detail": ...}`` shape DRF uses,
instead of crashing the request with a 500. Anything unrecognized falls
through to DRF's default handler (which handles APIException subclasses and
returns None for true server errors).

Registered in settings.REST_FRAMEWORK["EXCEPTION_HANDLER"].
"""
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import exception_handler as drf_exception_handler

from jobs.exceptions import JobError
from wallet.exceptions import (
    AmountMismatch,
    DuplicateOperation,
    InsufficientFunds,
    InvalidAmount,
    InvalidTopUpState,
)

_STATUS_BY_EXCEPTION = (
    (InsufficientFunds, status.HTTP_402_PAYMENT_REQUIRED),
    (InvalidAmount, status.HTTP_400_BAD_REQUEST),
    (AmountMismatch, status.HTTP_400_BAD_REQUEST),
    (DuplicateOperation, status.HTTP_409_CONFLICT),
    (InvalidTopUpState, status.HTTP_409_CONFLICT),
    (JobError, status.HTTP_400_BAD_REQUEST),
)


def custom_exception_handler(exc, context):
    for exc_class, http_status in _STATUS_BY_EXCEPTION:
        if isinstance(exc, exc_class):
            return Response({"detail": str(exc)}, status=http_status)
    return drf_exception_handler(exc, context)
