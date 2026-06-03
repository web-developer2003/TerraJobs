from rest_framework import generics, status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsWorker

from . import payments
from .models import LedgerEntry, Wallet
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
    """Provider payment callback. MUST verify the provider signature before
    trusting it — see payments.py TODOs. This view wires the seam.
    """
    # TODO(phase 2): verify request authenticity per provider before crediting.
    txn_id = request.data.get("transaction_id") or request.data.get("id")
    topup_id = request.data.get("topup_id")
    if not txn_id:
        return Response({"detail": "missing transaction id"},
                        status=status.HTTP_400_BAD_REQUEST)
    topup = payments.confirm_topup(
        provider_transaction_id=str(txn_id), topup_id=topup_id,
    )
    return Response({"status": topup.status, "wallet_credited": True})
