from rest_framework import serializers

from .models import LedgerEntry, TopUp, Wallet


class WalletSerializer(serializers.ModelSerializer):
    total = serializers.DecimalField(max_digits=14, decimal_places=2, read_only=True)
    meets_minimum = serializers.BooleanField(read_only=True)

    class Meta:
        model = Wallet
        fields = ("available", "reserved", "total", "currency", "meets_minimum")


class LedgerEntrySerializer(serializers.ModelSerializer):
    class Meta:
        model = LedgerEntry
        fields = (
            "id", "entry_type", "amount", "available_after", "reserved_after",
            "job", "note", "created_at",
        )


class TopUpCreateSerializer(serializers.Serializer):
    amount = serializers.DecimalField(max_digits=14, decimal_places=2, min_value=1000)
    provider = serializers.ChoiceField(
        choices=[TopUp.Provider.CLICK, TopUp.Provider.PAYME]
    )


class TopUpSerializer(serializers.ModelSerializer):
    class Meta:
        model = TopUp
        fields = (
            "id", "amount", "provider", "status", "provider_transaction_id",
            "created_at", "paid_at",
        )
