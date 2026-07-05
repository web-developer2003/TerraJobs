from decimal import Decimal

from django.conf import settings
from rest_framework import generics, status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsWorker

from . import payments
from .models import LedgerEntry, TopUp, Wallet
from .serializers import (
    LedgerEntrySerializer,
    TopUpCreateSerializer,
    WalletSerializer,
)


class MyWalletView(generics.RetrieveAPIView):
    serializer_class = WalletSerializer
    permission_classes = [IsWorker]

    def get_object(self):
        wallet, _ = Wallet.objects.get_or_create(user=self.request.user)
        return wallet


class LedgerListView(generics.ListAPIView):
    serializer_class = LedgerEntrySerializer
    permission_classes = [IsWorker]

    def get_queryset(self):
        return LedgerEntry.objects.filter(wallet__user=self.request.user)


class TopUpCreateView(APIView):
    permission_classes = [IsWorker]

    def post(self, request):
        serializer = TopUpCreateSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        wallet, _ = Wallet.objects.get_or_create(user=request.user)
        result = payments.create_topup(
            wallet=wallet,
            amount=serializer.validated_data["amount"],
            provider=serializer.validated_data["provider"],
        )
        return Response(result, status=status.HTTP_201_CREATED)


@api_view(["POST"])
@permission_classes([AllowAny])
def topup_callback(request, provider):
    """Provider payment callback.

    Hard-disabled (503) until provider signing keys are configured via env;
    when enabled, the provider signature is verified before anything in the
    payload is trusted.
    """
    if not settings.PAYMENT_CALLBACKS_ENABLED:
        return Response({"detail": "Payment callbacks are not configured."},
                        status=status.HTTP_503_SERVICE_UNAVAILABLE)

    if provider == TopUp.Provider.CLICK:
        # TODO(phase-f): implement Click's full prepare/complete action contract + error-code response shape (currently credits on any signed action and replies DRF-style).
        if not payments.verify_click_signature(request.data):
            return Response({"detail": "Invalid signature."},
                            status=status.HTTP_403_FORBIDDEN)
        txn_id = request.data.get("click_trans_id")
        topup_id = request.data.get("merchant_trans_id")
        amount = request.data.get("amount")
    elif provider == TopUp.Provider.PAYME:
        auth_header = request.headers.get("Authorization", "")
        if not payments.verify_payme_signature(auth_header):
            return Response({"detail": "Invalid signature."},
                            status=status.HTTP_403_FORBIDDEN)
        txn_id = request.data.get("transaction_id") or request.data.get("id")
        topup_id = request.data.get("topup_id")
        amount = request.data.get("amount")
    else:
        return Response({"detail": "Unknown provider."},
                        status=status.HTTP_400_BAD_REQUEST)

    if not txn_id or not topup_id or amount in (None, ""):
        return Response(
            {"detail": "Missing transaction id, top-up id or amount."},
            status=status.HTTP_400_BAD_REQUEST)
    try:
        provider_amount = Decimal(str(amount))
    except (ArithmeticError, ValueError, TypeError):
        return Response({"detail": "Invalid amount."},
                        status=status.HTTP_400_BAD_REQUEST)
    if not provider_amount.is_finite() or provider_amount <= 0:
        return Response({"detail": "Invalid amount."},
                        status=status.HTTP_400_BAD_REQUEST)
    try:
        topup = TopUp.objects.get(pk=int(topup_id), provider=provider)
    except (TopUp.DoesNotExist, TypeError, ValueError):
        return Response({"detail": "Top-up not found."},
                        status=status.HTTP_404_NOT_FOUND)
    topup = payments.confirm_topup(
        topup, provider_amount=provider_amount, transaction_id=str(txn_id),
    )
    return Response({"status": topup.status, "wallet_credited": True})
