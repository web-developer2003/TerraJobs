"""Chat helpers: get-or-create the conversation for a job, post messages, and
mark messages read (broadcasting a Telegram-style receipt to the sender)."""
import logging

from django.db import transaction
from django.utils import timezone

from jobs.models import JobAssignment

from .models import Conversation, Message

logger = logging.getLogger(__name__)


def attached_worker_user_ids(job):
    """User ids of every worker with a LIVE assignment on the job.

    ``JobAssignment`` is the authoritative "who is on this job" record — a job
    can carry `workers_needed` of them. ``Job.worker`` is only a legacy mirror
    of the FIRST assignment, kept here as a fallback so rows that predate the
    assignment backfill still resolve.
    """
    ids = set(
        job.assignments.exclude(status=JobAssignment.Status.CANCELLED)
        .values_list("worker__user_id", flat=True)
    )
    if job.worker_id:
        ids.add(job.worker.user_id)
    return ids


def get_or_create_conversation(*, job, user, other_user=None):
    """Return the (job, user, other_user) conversation, creating it as needed.

    Permission rules:
      - Hirer of the job can chat with any worker who has applied, and with
        EVERY attached worker. `other_user` must point to the desired worker.
      - A worker who applied — or who holds a live assignment — can chat with
        the hirer. `other_user` is ignored for workers (always the hirer).
      - Once the job's crew is full, the hirer may only chat with the workers
        actually on it (with one worker needed that is the classic "this job
        already has an attached worker" rule).

    Each (job, hirer, worker) pair gets its OWN conversation. So a hirer has
    one parallel thread per applicant AND one per attached worker.
    """
    hirer_user = job.hirer.user
    attached_user_ids = attached_worker_user_ids(job)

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
        if other_user.id not in attached_user_ids:
            # Not on the crew: only allowed while there are slots left to fill,
            # so the hirer can still talk to candidates for the open seats.
            if len(attached_user_ids) >= (job.workers_needed or 1):
                raise PermissionError(
                    "This job already has all the workers it needs."
                )
            # ...and only with someone who actually applied.
            if not job.applications.filter(
                worker__user_id=other_user.id
            ).exists():
                raise PermissionError(
                    "That worker has not applied to this job."
                )
        worker_user = other_user
    else:
        # Workers: identify their counterpart as the hirer; reject anyone else.
        if user.id in attached_user_ids:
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
