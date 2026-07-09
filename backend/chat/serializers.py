from rest_framework import serializers

from .models import Conversation, Message


class MessageSerializer(serializers.ModelSerializer):
    class Meta:
        model = Message
        fields = ("id", "conversation", "sender", "text", "created_at", "read_at")
        read_only_fields = ("sender", "created_at", "read_at", "conversation")


class ConversationSerializer(serializers.ModelSerializer):
    last_message = serializers.SerializerMethodField()
    unread_count = serializers.SerializerMethodField()
    # Chat titles show the job name, not a bare id (user request #4). job is a
    # non-nullable FK so this is always present.
    job_title = serializers.CharField(source="job.title", read_only=True)

    class Meta:
        model = Conversation
        fields = ("id", "job", "job_title", "participants", "created_at",
                  "last_message_at", "last_message", "unread_count")

    def get_last_message(self, obj):
        msg = obj.messages.last()
        return MessageSerializer(msg).data if msg else None

    def get_unread_count(self, obj):
        # Prefer the annotation from ConversationListView (a single aggregated
        # query, no N+1); fall back to a direct per-object count when the
        # instance wasn't annotated (e.g. JobConversationView serializing one
        # conversation). Count = the other party's messages this user hasn't
        # read yet.
        annotated = getattr(obj, "unread_count_annotated", None)
        if annotated is not None:
            return annotated
        request = self.context.get("request")
        if request is None:
            return 0
        return (
            obj.messages.filter(read_at__isnull=True)
            .exclude(sender=request.user)
            .count()
        )
