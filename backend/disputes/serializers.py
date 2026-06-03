from rest_framework import serializers

from .models import Dispute


class DisputeSerializer(serializers.ModelSerializer):
    class Meta:
        model = Dispute
        fields = (
            "id", "job", "opened_by", "reason", "status", "resolution",
            "resolved_by", "created_at", "resolved_at",
        )
        read_only_fields = (
            "opened_by", "status", "resolution", "resolved_by", "created_at",
            "resolved_at",
        )
