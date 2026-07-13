from rest_framework import generics, status
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import DeviceToken, Notification, NotificationPreference
from .serializers import (
    DeviceTokenSerializer,
    DeviceUnregisterSerializer,
    NotificationPreferenceSerializer,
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
PAGE_SIZE = 20


class NotificationListView(generics.ListAPIView):
    """Notification list with server-driven cursor pagination (Task C15),
    plus the missed-event delta branch (Task C14).

    Every branch returns the SAME envelope, ordered ``-id``:
    ``{"results": [...], "has_more": <bool>}``. ``pagination_class = None``
    disables DRF's global ``PageNumberPagination`` for this view only —
    every other endpoint keeps the default.

    ``?since_id=<id>`` (valid positive int) wins if present: rows with
    ``id > since_id``, newest first, capped at ``MAX_SINCE_RESULTS``. Any
    other value (missing, non-integer, non-positive) is treated as absent.

    Otherwise ``?before_id=<id>`` (valid positive int) returns rows with
    ``id < before_id``, newest first, ``PAGE_SIZE`` rows — the infinite-scroll
    cursor. With neither param, returns the newest ``PAGE_SIZE`` rows.
    ``has_more`` is computed by over-fetching one extra row.
    """

    serializer_class = NotificationSerializer
    permission_classes = [IsAuthenticated]
    pagination_class = None

    def get_queryset(self):
        return Notification.objects.filter(user=self.request.user)

    def get(self, request, *args, **kwargs):
        since_id = self._parse_int(request.query_params.get("since_id"))
        if since_id is not None:
            return self._since_response(since_id)
        before_id = self._parse_int(request.query_params.get("before_id"))
        qs = self.get_queryset().order_by("-id")
        if before_id is not None:
            qs = qs.filter(id__lt=before_id)
        rows = list(qs[: PAGE_SIZE + 1])
        has_more = len(rows) > PAGE_SIZE
        rows = rows[:PAGE_SIZE]
        serializer = self.get_serializer(rows, many=True)
        return Response({"results": serializer.data, "has_more": has_more})

    def _since_response(self, since_id):
        qs = self.get_queryset().filter(id__gt=since_id).order_by("-id")
        rows = list(qs[: MAX_SINCE_RESULTS + 1])
        has_more = len(rows) > MAX_SINCE_RESULTS
        rows = rows[:MAX_SINCE_RESULTS]
        serializer = self.get_serializer(rows, many=True)
        return Response({"results": serializer.data, "has_more": has_more})

    @staticmethod
    def _parse_int(raw):
        """A parseable positive int, or None for anything else (including
        <= 0) — a non-positive value is treated as absent, not an error.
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
        return Response({"status": "ok", "unread": 0})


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
        unread = Notification.objects.filter(
            user=request.user, read_at__isnull=True
        ).count()
        return Response({**NotificationSerializer(n).data, "unread": unread})


class NotificationUnreadCountView(APIView):
    """Cheap polling endpoint for the bell badge."""

    permission_classes = [IsAuthenticated]

    def get(self, request):
        count = Notification.objects.filter(
            user=request.user, read_at__isnull=True,
        ).count()
        return Response({"unread": count})


class NotificationSettingsView(APIView):
    """GET/PATCH the caller's per-category push preferences (Phase F / GB2).

    Body shape (both directions): ``{"chat": bool, "offers": bool,
    "job_status": bool}``. GET auto-creates a defaults-all-True row on first
    access. PATCH is partial — only supplied keys change; omitted ones keep
    their stored value. Muting a category suppresses only the OS push; the
    in-app row + websocket broadcast still fire (see the mute gate in
    ``services.push``).
    """

    permission_classes = [IsAuthenticated]

    def get(self, request):
        pref = NotificationPreference.load(request.user)
        return Response(NotificationPreferenceSerializer(pref).data)

    def patch(self, request):
        pref = NotificationPreference.load(request.user)
        serializer = NotificationPreferenceSerializer(
            pref, data=request.data, partial=True,
        )
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(serializer.data)
