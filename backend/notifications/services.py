"""Notification dispatch: persists an in-app Notification and sends FCM push.

Three delivery channels (see ``push``):
  1. Persisted in-app ``Notification`` row — the source of truth.
  2. Live websocket broadcast — instant in-app updates while the app is open.
  3. FCM push — OS-level notifications when the app is backgrounded/closed.

FCM is sent via the ``firebase-admin`` SDK and only activates when service-
account credentials are configured (``settings.FIREBASE_CREDENTIALS`` or the
``GOOGLE_APPLICATION_CREDENTIALS`` env var). Until then it safely no-ops with a
log line, so every other channel keeps working in development.
"""
import logging

from django.conf import settings

from .models import DeviceToken, Notification

logger = logging.getLogger(__name__)

# Lazily-initialised firebase_admin app; None until first use / if unavailable.
_firebase_app = None
_firebase_ready = False


def _get_firebase_app():
    """Initialise firebase_admin once. Returns the app, or None if unconfigured.

    Configuration precedence:
      1. settings.FIREBASE_CREDENTIALS — path to a service-account JSON file.
      2. GOOGLE_APPLICATION_CREDENTIALS env var (firebase default discovery).
    """
    global _firebase_app, _firebase_ready
    if _firebase_ready:
        return _firebase_app
    _firebase_ready = True  # only attempt initialisation once per process

    try:
        import firebase_admin
        from firebase_admin import credentials
    except ImportError:
        logger.info("firebase-admin not installed; FCM push disabled.")
        return None

    try:
        # Reuse an app initialised elsewhere if present.
        _firebase_app = firebase_admin.get_app()
        return _firebase_app
    except ValueError:
        pass

    cred_path = getattr(settings, "FIREBASE_CREDENTIALS", None)
    try:
        if cred_path:
            cred = credentials.Certificate(cred_path)
            _firebase_app = firebase_admin.initialize_app(cred)
        else:
            # Falls back to GOOGLE_APPLICATION_CREDENTIALS if set.
            _firebase_app = firebase_admin.initialize_app()
        return _firebase_app
    except Exception:
        logger.warning(
            "FCM credentials not configured; push disabled "
            "(set FIREBASE_CREDENTIALS to a service-account JSON path).",
        )
        _firebase_app = None
        return None


def _send_fcm(tokens, title, body, data):
    """Send a push to a list of device tokens via FCM.

    No-ops (with a log line) when there are no tokens or Firebase isn't
    configured. Dead/invalid tokens returned by FCM are deactivated so we stop
    pushing to them.
    """
    if not tokens:
        return

    app = _get_firebase_app()
    if app is None:
        logger.info(
            "FCM push (disabled) -> %s devices: %s / %s",
            len(tokens), title, body,
        )
        return

    from firebase_admin import messaging

    # FCM data payload values must all be strings.
    str_data = {k: str(v) for k, v in (data or {}).items() if v is not None}

    message = messaging.MulticastMessage(
        tokens=tokens,
        notification=messaging.Notification(title=title, body=body),
        data=str_data,
        android=messaging.AndroidConfig(priority="high"),
    )
    try:
        response = messaging.send_each_for_multicast(message, app=app)
    except Exception:
        logger.exception("FCM multicast send failed")
        return

    # Prune tokens FCM reports as unregistered/invalid.
    dead = []
    for token, resp in zip(tokens, response.responses):
        if resp.success:
            continue
        err = getattr(resp, "exception", None)
        code = getattr(err, "code", "") or ""
        if "registration-token-not-registered" in str(code) or \
                "invalid-argument" in str(code):
            dead.append(token)
    if dead:
        DeviceToken.objects.filter(token__in=dead).update(is_active=False)
        logger.info("Deactivated %s stale FCM tokens", len(dead))


def _broadcast_ws(notification):
    """Push a freshly-created notification to the user's live websocket group.

    Best-effort: if the channel layer isn't configured or the user has no open
    socket, this is a no-op. The in-app notification is still persisted, so the
    next REST poll / app open will pick it up.
    """
    try:
        from asgiref.sync import async_to_sync
        from channels.layers import get_channel_layer

        channel_layer = get_channel_layer()
        if channel_layer is None:
            return

        user = notification.user
        unread = Notification.objects.filter(
            user=user, read_at__isnull=True
        ).count()
        payload = {
            "type": "notification",
            "unread": unread,
            "notification": {
                "id": notification.id,
                "title": notification.title,
                "body": notification.body,
                "data": notification.data,
                "created_at": notification.created_at.isoformat(),
                "read_at": None,
            },
            # Hoisted to the top level so the client can react without digging.
            "event": notification.data.get("type"),
            "job_id": notification.data.get("job_id"),
        }
        async_to_sync(channel_layer.group_send)(
            f"user_{user.id}",
            {"type": "notify.event", "payload": payload},
        )
    except Exception:  # pragma: no cover - realtime is non-critical
        logger.exception("Failed to broadcast notification over websocket")


def push(user, title, body, data=None):
    """Persist an in-app notification and fan it out to the user's devices.

    Three delivery channels, all best-effort except persistence:
      1. Persist an in-app Notification row (source of truth).
      2. Broadcast it live over the user's websocket (instant in-app update).
      3. Send an FCM push to the user's registered devices (background push).
    """
    data = data or {}
    notification = Notification.objects.create(
        user=user, title=title, body=body, data=data
    )
    # Defer the live broadcast until the surrounding DB transaction commits, so
    # the client's auto-refresh never races ahead of the data it's fetching.
    # Runs immediately when there's no open transaction (e.g. chat messages).
    from django.db import transaction

    transaction.on_commit(lambda: _broadcast_ws(notification))
    tokens = list(
        DeviceToken.objects.filter(user=user, is_active=True)
        .values_list("token", flat=True)
    )
    _send_fcm(tokens, title, body, data)


# --- event helpers ------------------------------------------------------
def notify_new_message(message):
    convo = message.conversation
    for participant in convo.participants.exclude(id=message.sender_id):
        push(
            participant,
            title="New message",
            body=message.text[:120],
            data={"type": "chat", "conversation_id": convo.id,
                  "job_id": convo.job_id},
        )


def notify_application_received(job, worker):
    push(
        job.hirer.user,
        title="New applicant",
        body=f"A worker applied to '{job.title}'.",
        data={"type": "application", "job_id": job.id},
    )


def notify_worker_attached(job):
    if job.worker_id:
        push(
            job.worker.user,
            title="You got the job!",
            body=f"You were selected for '{job.title}'.",
            data={"type": "attached", "job_id": job.id},
        )


def notify_offer_received(job, worker_profile):
    """Hirer has offered a job to this worker; awaiting accept/decline."""
    push(
        worker_profile.user,
        title="Job offer",
        body=f"You've been offered '{job.title}'. Accept or decline.",
        data={"type": "offer", "job_id": job.id},
    )


def notify_offer_accepted(job, worker_profile):
    """Worker accepted; tell the hirer the job is on."""
    push(
        job.hirer.user,
        title="Offer accepted",
        body=f"{worker_profile.user.get_full_name() or worker_profile.user.phone} "
             f"accepted your offer for '{job.title}'.",
        data={"type": "offer_accepted", "job_id": job.id},
    )


def notify_offer_declined(job, worker_profile):
    """Worker declined; tell the hirer they can offer to someone else."""
    push(
        job.hirer.user,
        title="Offer declined",
        body=f"{worker_profile.user.get_full_name() or worker_profile.user.phone} "
             f"declined your offer for '{job.title}'. You can offer to another applicant.",
        data={"type": "offer_declined", "job_id": job.id},
    )


def notify_offer_rescinded(job, worker_profile):
    """Hirer rescinded the offer; tell the worker so their offer card clears."""
    push(
        worker_profile.user,
        title="Offer withdrawn",
        body=f"The offer for '{job.title}' was withdrawn by the hirer.",
        data={"type": "offer_rescinded", "job_id": job.id},
    )


def notify_day_submitted(job_day, *, with_proof=True):
    """Worker submitted a day for confirmation (with or without a photo).

    Tells the hirer to review/confirm so commission can be captured.
    """
    job = job_day.job
    detail = "uploaded proof for" if with_proof else "marked done"
    push(
        job.hirer.user,
        title="Work submitted",
        body=f"The worker {detail} Day {job_day.day_index} of "
             f"'{job.title}'. Please confirm.",
        data={"type": "day_submitted", "job_id": job.id,
              "day_id": job_day.id},
    )


def notify_day_confirmed(job_day):
    job = job_day.job
    if job.worker_id:
        push(
            job.worker.user,
            title="Work confirmed",
            body=f"Day {job_day.day_index} of '{job.title}' was confirmed.",
            data={"type": "day_confirmed", "job_id": job.id},
        )
