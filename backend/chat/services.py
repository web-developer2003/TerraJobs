"""Chat helpers: get-or-create the conversation for a job, post messages, and
mark messages read (broadcasting a Telegram-style receipt to the sender)."""
import logging

from django.db import transaction
from django.utils import timezone

from .models import Conversation, Message

logger = logging.getLogger(__name__)


def get_or_create_conversation(*, job, user, other_user=None):
    """Return the (job, user, other_user) conversation, creating it as needed.

    Permission rules:
      - Hirer of the job can chat with any worker who has applied (or the
        attached worker). `other_user` must point to the desired worker.
      - A worker who applied can chat with the hirer. `other_user` is ignored
        for workers (always resolves to the hirer).
      - Once a worker is ATTACHED, only that worker (plus the hirer) can chat.

    Each (job, hirer, worker) pair gets its OWN conversation. So a hirer may
    have multiple parallel threads on the same job, one per applicant.
    """
    hirer_user = job.hirer.user
    attached_worker_user = job.worker.user if job.worker_id else None

    if user.id == hirer_user.id:
        # Hirer must specify which worker they want to chat with.
        if other_user is None:
            # Backwards-compat: if there's already exactly one conversation,
            # return it. Otherwise the API caller needs to specify.
            existing = list(job.conversations.all()[:2])
            if len(existing) == 1:
                return existing[0]
            raise PermissionError(
                "Hirer must specify which worker to chat with (?with=<user_id>)."
            )
        # If the job is already attached, only the attached worker is allowed.
        if attached_worker_user and attached_worker_user.id != other_user.id:
            raise PermissionError(
                "This job already has an attached worker."
            )
        # Otherwise the other_user must have an application on this job.
        if not job.applications.filter(worker__user_id=other_user.id).exists():
            raise PermissionError("That worker has not applied to this job.")
        worker_user = other_user
    else:
        # Workers: identify their counterpart as the hirer; reject anyone else.
        if attached_worker_user and user.id == attached_worker_user.id:
            worker_user = user
        elif job.applications.filter(worker__user_id=user.id).exists():
            worker_user = user
        else:
            raise PermissionError("Not a participant of this job.")

    # Find existing conversation with exactly these two participants.
    conversation = (
        Conversation.objects
        .filter(job=job, participants=hirer_user)
        .filter(participants=worker_user)
        .first()
    )
    if conversation is None:
        conversation = Conversation.objects.create(job=job)
        conversation.participants.add(hirer_user, worker_user)
    return conversation


def post_message(*, conversation, sender, text):
    message = Message.objects.create(
        conversation=conversation, sender=sender, text=text
    )
    conversation.last_message_at = timezone.now()
    conversation.save(update_fields=["last_message_at"])
    return message


# --- read receipts (Phase G / G1) ---------------------------------------
def messages_read_frame(*, conversation_id, reader_id, message_ids, read_at):
    """The single definition of the ``messages_read`` wire frame.

    Both read paths build it here so the shape can never drift between them:
    the websocket consumer's per-message mark-read and the REST GET's
    conversation-wide mark-read.
    """
    return {
        "type": "messages_read",
        "conversation_id": int(conversation_id),
        "reader_id": reader_id,
        "message_ids": list(message_ids),
        "read_at": read_at.isoformat(),
    }


def broadcast_message(message):
    """Best-effort fan-out of a new message to its conversation group.

    The websocket send path group_sends from inside the consumer, but a
    message posted over REST used to reach nobody on that group — so a
    recipient sitting in an open chat screen saw nothing until they reloaded.
    Both send paths must broadcast or "realtime chat" is only half real.

    The frame mirrors the consumer's ``chat.message`` payload exactly so the
    client has one shape to parse. Clients must dedupe by ``id``: the sender
    is in the group too and will receive an echo of the message it just
    optimistically appended. Never raises — realtime is non-critical and the
    row is already committed.
    """
    try:
        from asgiref.sync import async_to_sync
        from channels.layers import get_channel_layer

        channel_layer = get_channel_layer()
        if channel_layer is None:
            return
        async_to_sync(channel_layer.group_send)(
            f"chat_{message.conversation_id}",
            {
                "type": "chat.message",
                "message": {
                    "id": message.id,
                    "conversation": message.conversation_id,
                    "sender": message.sender_id,
                    "text": message.text,
                    "created_at": message.created_at.isoformat(),
                },
            },
        )
    except Exception:  # pragma: no cover - realtime is non-critical
        logger.exception("Failed to broadcast message over websocket")


def broadcast_messages_read(frame):
    """Best-effort fan-out of a read receipt to the conversation group.

    Sent from a *sync* context (the REST path); the consumer's own async path
    awaits ``group_send`` directly instead of coming through here. Never
    raises: realtime is non-critical, and the ``read_at`` columns are already
    committed by the time this runs — the next REST fetch reflects them
    regardless.
    """
    try:
        from asgiref.sync import async_to_sync
        from channels.layers import get_channel_layer

        channel_layer = get_channel_layer()
        if channel_layer is None:
            return
        async_to_sync(channel_layer.group_send)(
            f"chat_{frame['conversation_id']}",
            {"type": "messages.read", "payload": frame},
        )
    except Exception:  # pragma: no cover - realtime is non-critical
        logger.exception("Failed to broadcast read receipt over websocket")


def mark_conversation_read(*, conversation, reader):
    """Mark every unread message from the OTHER party as read and tell the
    sender. Returns the ids actually flipped (empty list -> nothing to do).

    The ids are captured *before* the ``update()`` so the broadcast names
    exactly the messages this call transitioned — never ones that were
    already read. Nothing is broadcast when the id list is empty, so a
    repeated GET on an already-read conversation is silent (no receipt
    storm, no loop).
    """
    unread = (
        Message.objects
        .filter(conversation=conversation, read_at__isnull=True)
        .exclude(sender=reader)
    )
    message_ids = list(unread.values_list("id", flat=True))
    if not message_ids:
        return []

    read_at = timezone.now()
    Message.objects.filter(id__in=message_ids).update(read_at=read_at)
    frame = messages_read_frame(
        conversation_id=conversation.id, reader_id=reader.id,
        message_ids=message_ids, read_at=read_at,
    )
    transaction.on_commit(lambda: broadcast_messages_read(frame))
    return message_ids
