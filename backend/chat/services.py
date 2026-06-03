"""Chat helpers: get-or-create the conversation for a job and post messages."""
from django.utils import timezone

from .models import Conversation, Message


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
