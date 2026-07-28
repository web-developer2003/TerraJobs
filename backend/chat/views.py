from django.db.models import Count, F, Q
from rest_framework import generics, status
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from jobs.models import Job

from . import services
from .models import Conversation, Message
from .serializers import ConversationSerializer, MessageSerializer


class ConversationListView(generics.ListAPIView):
    serializer_class = ConversationSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        user = self.request.user
        # Annotate the per-conversation unread count in one aggregated query
        # (distinct=True guards against row multiplication from the
        # participants M2M join) so the serializer never does an N+1 count.
        return (
            Conversation.objects.filter(participants=user)
            .annotate(
                unread_count_annotated=Count(
                    "messages",
                    filter=Q(messages__read_at__isnull=True)
                    & ~Q(messages__sender=user),
                    distinct=True,
                )
            )
            .prefetch_related("messages")
            .distinct()
            # nulls_last so never-messaged conversations sort to the BOTTOM on
            # Postgres too (DESC puts NULLs first there; SQLite puts them last).
            .order_by(F("last_message_at").desc(nulls_last=True), "-id")
        )


class ConversationUnreadCountView(APIView):
    """Nav-level chat badge source: total unread across all the user's
    conversations, mirroring NotificationUnreadCountView's shape. After C11
    stops writing a Notification row per chat message, this Message-table read
    is the sole source of truth for the Chat-tab badge."""

    permission_classes = [IsAuthenticated]

    def get(self, request):
        count = (
            Message.objects.filter(
                conversation__participants=request.user, read_at__isnull=True
            )
            .exclude(sender=request.user)
            .count()
        )
        return Response({"unread": count})


class JobConversationView(APIView):
    """Get (or open) the conversation for a job."""

    permission_classes = [IsAuthenticated]

    def get(self, request, job_id=None):
        job = generics.get_object_or_404(Job, pk=job_id)
        other_user = None
        with_param = request.query_params.get("with")
        if with_param:
            from django.contrib.auth import get_user_model
            User = get_user_model()
            try:
                other_user = User.objects.get(pk=int(with_param))
            except (User.DoesNotExist, ValueError, TypeError):
                return Response({"detail": "Invalid 'with' user id."},
                                status=status.HTTP_400_BAD_REQUEST)
        try:
            conversation = services.get_or_create_conversation(
                job=job, user=request.user, other_user=other_user,
            )
        except PermissionError as exc:
            return Response({"detail": str(exc)},
                            status=status.HTTP_403_FORBIDDEN)
        # Pass request context so unread_count reflects this user (the instance
        # isn't annotated on this single-object path).
        return Response(
            ConversationSerializer(conversation, context={"request": request}).data
        )


class MessageListCreateView(generics.ListCreateAPIView):
    serializer_class = MessageSerializer
    permission_classes = [IsAuthenticated]

    def get_conversation(self):
        conversation = generics.get_object_or_404(
            Conversation, pk=self.kwargs["conversation_id"]
        )
        if not conversation.participants.filter(id=self.request.user.id).exists():
            self.permission_denied(self.request, message="Not a participant.")
        return conversation

    def get_queryset(self):
        conversation = self.get_conversation()
        # Mark unread messages from the other party as read, and tell the
        # sender which ids just flipped (Phase G / G1 read receipts) over the
        # conversation's websocket group. No-ops silently when there was
        # nothing unread.
        services.mark_conversation_read(
            conversation=conversation, reader=self.request.user,
        )
        return conversation.messages.all()

    def create(self, request, *args, **kwargs):
        conversation = self.get_conversation()
        text = (request.data.get("text") or "").strip()
        if not text:
            return Response({"detail": "Message text required."},
                            status=status.HTTP_400_BAD_REQUEST)
        message = services.post_message(
            conversation=conversation, sender=request.user, text=text
        )
        # Fan out to anyone with this conversation open. Without this a
        # REST-sent message only reached the recipient's *user* socket (badge
        # + inbox), never their open chat screen, so the thread looked frozen
        # until reload. The websocket send path broadcasts from the consumer.
        services.broadcast_message(message)
        # Phase 4: push to the other participant via websocket + FCM.
        from notifications.services import notify_new_message
        notify_new_message(message)
        return Response(MessageSerializer(message).data,
                        status=status.HTTP_201_CREATED)
