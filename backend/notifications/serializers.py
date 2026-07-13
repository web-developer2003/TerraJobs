from rest_framework import serializers

from .models import DeviceToken, Notification, NotificationPreference


class DeviceTokenSerializer(serializers.ModelSerializer):
    class Meta:
        model = DeviceToken
        fields = ("id", "token", "platform", "is_active", "created_at")
        read_only_fields = ("created_at",)


class DeviceUnregisterSerializer(serializers.Serializer):
    token = serializers.CharField()


class NotificationSerializer(serializers.ModelSerializer):
    class Meta:
        model = Notification
        fields = ("id", "title", "body", "data", "read_at", "created_at")
        read_only_fields = fields


class NotificationPreferenceSerializer(serializers.ModelSerializer):
    """Per-category push switches. PATCH is partial (see the view), so a
    request supplying only ``offers`` leaves ``chat``/``job_status`` untouched.
    """

    class Meta:
        model = NotificationPreference
        fields = ("chat", "offers", "job_status")
