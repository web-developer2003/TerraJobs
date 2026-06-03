"""In-app chat between a hirer and a worker about a job.

Keeping the conversation in-app (rather than handing out phone numbers) is part
of the anti-disintermediation strategy: the relationship stays anchored to the
platform. Real-time delivery (websockets) is Phase 4; this models the data.
"""
from django.conf import settings
from django.db import models


class Conversation(models.Model):
    job = models.ForeignKey(
        "jobs.Job", on_delete=models.CASCADE, related_name="conversations"
    )
    participants = models.ManyToManyField(
        settings.AUTH_USER_MODEL, related_name="conversations"
    )
    created_at = models.DateTimeField(auto_now_add=True)
    last_message_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-last_message_at", "-created_at"]

    def __str__(self) -> str:
        return f"Conversation for Job #{self.job_id}"


class Message(models.Model):
    conversation = models.ForeignKey(
        Conversation, on_delete=models.CASCADE, related_name="messages"
    )
    sender = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="messages_sent",
    )
    text = models.TextField()
    created_at = models.DateTimeField(auto_now_add=True)
    read_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["created_at"]

    def __str__(self) -> str:
        return f"Msg from {self.sender_id} in conv {self.conversation_id}"
