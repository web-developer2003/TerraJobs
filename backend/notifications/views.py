from rest_framework import generics, status
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import DeviceToken, Notification
from .serializers import (
    DeviceTokenSerializer,
    DeviceUnregisterSerializer,
    NotificationSerializer,
)


class RegisterDeviceView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = DeviceTokenSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        token = serializer.validated_data["token"]
        obj, _ = DeviceToken.objects.update_or_create(
            token=token,
            defaults={
                "user": request.user,
                "platform": serializer.validated_data["platform"],
                "is_active": True,
            },
        )
        return Response(DeviceTokenSerializer(obj).data,
                        status=status.HTTP_201_CREATED)


class UnregisterDeviceView(APIView):
    """Logout-flow token teardown (C10).

    Idempotent: an unknown, already-inactive, or another user's token all
    return 204 with no visible difference to the caller — scoping to
    ``user=request.user`` means a token string belonging to a different
    user is silently treated as "not mine" rather than deactivating
    someone else's device (token is globally unique, so this filter is
    exactly "this token, if it's mine").

    Deactivates (``is_active=False``) rather than deletes, matching the
    dead-token pruning convention in ``services._prune_dead_tokens`` — the
    row's ``is_active`` flag is already the codebase's canonical "should
    this token receive push" signal, and only active tokens are ever
    queried for sends, so deactivating fully achieves the teardown while
    preserving ``created_at``/``last_seen_at`` history and letting a later
    ``devices/register/`` call (``update_or_create`` by ``token``)
    reactivate the same row if the same physical device logs back in.
    """

    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = DeviceUnregisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        DeviceToken.objects.filter(
            token=serializer.validated_data["token"], user=request.user,
        ).update(is_active=False)
        return Response(status=status.HTTP_204_NO_CONTENT)


class NotificationListView(generics.ListAPIView):
    serializer_class = NotificationSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return Notification.objects.filter(user=self.request.user)


class MarkNotificationsReadView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        from django.utils import timezone
        Notification.objects.filter(
            user=request.user, read_at__isnull=True
        ).update(read_at=timezone.now())
        return Response({"status": "ok"})


class MarkOneNotificationReadView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, pk=None):
        from django.utils import timezone
        try:
            n = Notification.objects.get(pk=pk, user=request.user)
        except Notification.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if n.read_at is None:
            n.read_at = timezone.now()
            n.save(update_fields=["read_at"])
        return Response(NotificationSerializer(n).data)


class NotificationUnreadCountView(APIView):
    """Cheap polling endpoint for the bell badge."""

    permission_classes = [IsAuthenticated]

    def get(self, request):
        count = Notification.objects.filter(
            user=request.user, read_at__isnull=True,
        ).count()
        return Response({"unread": count})
