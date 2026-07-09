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


MAX_SINCE_RESULTS = 200


class NotificationListView(generics.ListAPIView):
    """Notification list, plus a missed-event delta branch (Task C14).

    ``?since_id=<id>`` (valid positive int) returns
    ``{"results": [...], "has_more": <bool>}`` — rows with ``id > since_id``,
    newest first, capped at ``MAX_SINCE_RESULTS``. Any other value (missing,
    non-integer, non-positive) is treated as absent and falls through to the
    unchanged DRF-paginated response — offline clients on an older app build
    must never see a 400 here. Task C15 replaces that fallback path with real
    cursor pagination; this branch is untouched by that later change.
    """

    serializer_class = NotificationSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return Notification.objects.filter(user=self.request.user)

    def get(self, request, *args, **kwargs):
        since_id = self._parse_since_id(request.query_params.get("since_id"))
        if since_id is not None:
            qs = self.get_queryset().filter(id__gt=since_id).order_by("-id")
            rows = list(qs[: MAX_SINCE_RESULTS + 1])
            has_more = len(rows) > MAX_SINCE_RESULTS
            rows = rows[:MAX_SINCE_RESULTS]
            serializer = self.get_serializer(rows, many=True)
            return Response({"results": serializer.data, "has_more": has_more})
        return super().get(request, *args, **kwargs)

    @staticmethod
    def _parse_since_id(raw):
        """A parseable positive int, or None for anything else (including
        <= 0) — a non-positive since_id is treated as absent, not an error.
        """
        try:
            if raw is None:
                return None
            value = int(raw)
        except (TypeError, ValueError):
            return None
        return value if value > 0 else None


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
