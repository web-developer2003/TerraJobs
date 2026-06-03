from django.utils import timezone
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
        return (
            Conversation.objects.filter(participants=self.request.user)
            .prefetch_related("messages")
            .distinct()
        )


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
        return Response(ConversationSerializer(conversation).data)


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
        # Mark unread messages from the other party as read.
        Message.objects.filter(
            conversation=conversation, read_at__isnull=True
        ).exclude(sender=self.request.user).update(read_at=timezone.now())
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
        # Phase 4: push to the other participant via websocket + FCM.
        from notifications.services import notify_new_message
        notify_new_message(message)
        return Response(MessageSerializer(message).data,
                        status=status.HTTP_201_CREATED)
