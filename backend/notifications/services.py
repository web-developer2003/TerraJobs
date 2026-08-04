"""Notification dispatch: persists an in-app Notification and sends FCM push.

Three delivery channels (see ``push``):
  1. Persisted in-app ``Notification`` row — the source of truth.
  2. Live websocket broadcast — instant in-app updates while the app is open.
  3. FCM push — OS-level notifications when the app is backgrounded/closed,
     dispatched off the request path (see "FCM dispatch" below).

FCM is sent via the ``firebase-admin`` SDK and only activates when service-
account credentials are configured (``settings.FIREBASE_CREDENTIALS`` or the
``GOOGLE_APPLICATION_CREDENTIALS`` env var). Until then it safely no-ops with a
log line, so every other channel keeps working in development.

FCM dispatch: ``push()`` never blocks on the network. The actual send is
deferred until the surrounding DB transaction commits (``transaction.
on_commit``, matching the websocket broadcast) and then handed to a small
module-level ``ThreadPoolExecutor`` so the HTTP request / chat consumer
returns immediately. Each chunk of up to 500 tokens (FCM's per-multicast
limit) is retried a few times with exponential backoff before being given up
on. Tests never hit Google: they monkeypatch the module-level ``_fcm_sendable``
seam instead of stubbing the network.
"""
import logging
import os
import time
from concurrent.futures import ThreadPoolExecutor

from django.conf import settings
from django.db import close_old_connections, transaction

from .models import DeviceToken, Notification, NotificationPreference

logger = logging.getLogger(__name__)

# Bounded pool for off-request FCM sends. Small on purpose: this is I/O-bound
# fan-out to Google's servers, not CPU work, and we never want push traffic to
# be able to exhaust process resources.
_FCM_EXECUTOR = ThreadPoolExecutor(max_workers=4, thread_name_prefix="fcm-send")
_FCM_CHUNK_SIZE = 500          # FCM MulticastMessage hard limit
_FCM_MAX_ATTEMPTS = 3          # 1 initial + 2 retries
_FCM_BACKOFF_BASE = 0.5        # seconds; exponential: 0.5, 1.0

# Lazily-initialised firebase_admin app; None until first use / if unavailable.
_firebase_app = None
_firebase_ready = False


def _get_firebase_app():
    """Initialise firebase_admin once. Returns the app, or None if unconfigured.

    Configuration precedence:
      1. settings.FIREBASE_CREDENTIALS — path to a service-account JSON file.
      2. GOOGLE_APPLICATION_CREDENTIALS env var (firebase default discovery).

    Neither configured -> hard no-op: ``initialize_app()`` is never called.
    Calling it with zero credentials configured still *succeeds* (Application
    Default Credentials discovery is lazy and only fails later, at actual
    credential-fetch time), which would otherwise leave this gate decorative:
    every push would reach ``send_each_for_multicast`` and only fail deep
    inside the retry loop instead of no-op'ing here as documented.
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
    if not cred_path and not os.environ.get("GOOGLE_APPLICATION_CREDENTIALS"):
        logger.info("FCM push disabled (FIREBASE_CREDENTIALS unset)")
        return None

    try:
        if cred_path:
            cred = credentials.Certificate(cred_path)
            _firebase_app = firebase_admin.initialize_app(cred)
        else:
            # GOOGLE_APPLICATION_CREDENTIALS is set (checked above) — this is
            # the standard GCP deploy path, legitimately using ADC discovery.
            _firebase_app = firebase_admin.initialize_app()
        return _firebase_app
    except Exception:
        logger.warning(
            "FCM credentials not configured; push disabled "
            "(set FIREBASE_CREDENTIALS to a service-account JSON path).",
        )
        _firebase_app = None
        return None


def _default_fcm_sendable(message, app):
    """Real send: calls the firebase-admin SDK.

    Tests monkeypatch the module-level ``_fcm_sendable`` name (not this
    function directly) so the real network call is never exercised.
    """
    from firebase_admin import messaging

    return messaging.send_each_for_multicast(message, app=app)


# Indirection seam for tests: ``services._fcm_sendable = fake_fn``.
_fcm_sendable = _default_fcm_sendable


def _active_tokens(user):
    """Active FCM device tokens for a user, as a plain list."""
    return list(
        DeviceToken.objects.filter(user=user, is_active=True)
        .values_list("token", flat=True)
    )


def _prune_dead_tokens(tokens, response):
    """Deactivate only tokens FCM reports as durably unregistered. A per-token
    exception that is NOT UnregisteredError (e.g. a transient send failure
    surfaced per-token, or any other FCM error class) leaves the token active
    — only a chunk-level exception triggers the C7 retry path; this function
    only ever runs after a *successful* chunk send, so "retried" and "pruned"
    are mutually exclusive code paths by construction.

    Per-token failures that are NOT UnregisteredError are not retried (that
    re-enqueue is deferred to a future change) but are at least counted and
    logged here so a silently-dropped transient delivery is observable rather
    than invisible.
    """
    from firebase_admin import messaging

    dead = []
    transient = 0
    for token, resp in zip(tokens, response.responses):
        if resp.success:
            continue
        if isinstance(getattr(resp, "exception", None), messaging.UnregisteredError):
            dead.append(token)
        else:
            transient += 1

    if dead:
        DeviceToken.objects.filter(token__in=dead).update(is_active=False)
        logger.info("Deactivated %s stale FCM tokens", len(dead))
    if transient:
        logger.warning(
            "FCM: %s transient per-token failures not retried", transient,
        )


def _send_fcm_chunk(tokens, title, body, data, *, collapse_key, channel_id, badge):
    """Send one chunk (<=500 tokens) of an FCM multicast.

    Runs on an executor thread — never on the request path. No-ops (with a
    log line) if Firebase isn't configured, matching the previous dev-mode
    fallback. Retries transient send failures with exponential backoff; on
    final failure it logs and gives up silently since nothing downstream is
    waiting to catch an exception from a background thread.

    ``channel_id``/``collapse_key`` drive Android delivery (notification
    channel + tray-collapsing); ``apns`` is built unconditionally (inert
    without a paid Apple developer account, but structurally correct and
    unit-testable via the fake sendable).

    Runs on a ``fcm-send`` executor thread, so Django's ``request_finished``
    signal (which normally calls ``close_old_connections()`` at the end of a
    request) never fires here. Any ORM call made on this thread (e.g. inside
    ``_prune_dead_tokens``) lazily opens its own DB connection that nothing
    else would ever close — the whole body therefore runs inside a
    try/finally that force-closes it, so a worker thread never accumulates a
    connection across tasks.
    """
    try:
        app = _get_firebase_app()
        if app is None:
            logger.info(
                "FCM push (disabled) -> %s devices: %s / %s",
                len(tokens), title, body,
            )
            return

        # FCM data payload values must all be strings.
        str_data = {k: str(v) for k, v in (data or {}).items() if v is not None}

        from firebase_admin import messaging

        android_notification = messaging.AndroidNotification(
            channel_id=channel_id, tag=collapse_key,
        )
        android = messaging.AndroidConfig(
            priority="high", collapse_key=collapse_key, notification=android_notification,
        )
        apns = messaging.APNSConfig(
            headers={"apns-collapse-id": collapse_key} if collapse_key else None,
            payload=messaging.APNSPayload(
                aps=messaging.Aps(
                    alert=messaging.ApsAlert(title=title, body=body),
                    badge=badge, sound="default", content_available=True,
                ),
            ),
        )

        message = messaging.MulticastMessage(
            tokens=tokens,
            notification=messaging.Notification(title=title, body=body),
            data=str_data,
            android=android,
            apns=apns,
        )

        response = None
        for attempt in range(_FCM_MAX_ATTEMPTS):
            try:
                response = _fcm_sendable(message, app)
                break
            except Exception:
                if attempt == _FCM_MAX_ATTEMPTS - 1:
                    logger.exception(
                        "FCM multicast send failed after %s attempts",
                        _FCM_MAX_ATTEMPTS,
                    )
                    return
                logger.warning(
                    "FCM multicast send failed (attempt %s/%s); retrying",
                    attempt + 1, _FCM_MAX_ATTEMPTS,
                )
                time.sleep(_FCM_BACKOFF_BASE * 2 ** attempt)

        # Pruning is best-effort housekeeping, not part of the send itself:
        # a failure here (e.g. a dropped DB connection) must be logged, never
        # silently lost. ``_dispatch_fcm`` discards the Future from
        # ``.submit()``, so an uncaught exception here would otherwise vanish
        # with zero observability and could look like pruning "just stopped"
        # on that worker.
        try:
            _prune_dead_tokens(tokens, response)
        except Exception:
            logger.exception("Failed to prune dead FCM tokens")
    finally:
        # Release this thread's lazily-opened DB connection. Executor threads
        # never see Django's request_finished signal, so without this a
        # connection leaks per worker and later fails after a server-side
        # idle timeout drops it out from under us.
        close_old_connections()


def _dispatch_fcm(tokens, title, body, data, *, collapse_key=None, channel_id=None, badge=None):
    """Chunk tokens into <=500-token groups and submit each chunk to the
    module-level executor. Returns immediately — never blocks the caller.

    No-ops synchronously (no executor submission at all) when ``tokens`` is
    empty, so tests asserting "no push for a user with zero devices" need no
    executor/on_commit machinery.
    """
    if not tokens:
        return

    chunks = [
        tokens[i:i + _FCM_CHUNK_SIZE]
        for i in range(0, len(tokens), _FCM_CHUNK_SIZE)
    ]
    for chunk in chunks:
        _FCM_EXECUTOR.submit(
            _send_fcm_chunk, chunk, title, body, data,
            collapse_key=collapse_key, channel_id=channel_id, badge=badge,
        )


# Android notification channel per event kind (client defines exactly three
# channels: "chat", "offers", "job_status" — see spec §6.1). Anything not
# explicitly mapped here falls back to "job_status" rather than raising, so a
# future kind added without updating this table still gets a sane channel.
_CHANNEL_BY_KIND = {
    "chat": "chat",
    "application": "offers", "attached": "offers", "offer": "offers",
    "offer_accepted": "offers", "offer_declined": "offers", "offer_rescinded": "offers",
    "day_submitted": "job_status", "day_confirmed": "job_status",
}


def _channel_for_kind(kind):
    return _CHANNEL_BY_KIND.get(kind, "job_status")


def _push_allowed(user, kind):
    """Whether the recipient permits an OS-level FCM push for this ``kind``.

    Gates ONLY the FCM leg (Phase F / GB2): callers still persist the
    in-app Notification row and broadcast over the websocket regardless, so
    notification history and the unread badge stay intact — a muted category
    suppresses the OS push alone. The category is ``_channel_for_kind(kind)``
    ("chat" | "offers" | "job_status"), which is exactly a boolean field on
    ``NotificationPreference``; ``getattr`` reads it, defaulting to allowed if
    an unmapped category ever slips through.
    """
    category = _channel_for_kind(kind)
    return getattr(NotificationPreference.load(user), category, True)


def _route_for(kind, *, job_id=None, conversation_id=None):
    """Deep-link route the client navigates to when the push is tapped."""
    if kind == "chat" and conversation_id is not None:
        return f"/chat/{conversation_id}"
    if job_id is not None:
        return f"/job/{job_id}"
    return None


def _collapse_key_for(kind, conversation_id):
    """Only chat pushes collapse (one tray entry per conversation, not per
    message). Offer/job-status pushes are each individually meaningful and
    must never collapse into one another."""
    if kind == "chat" and conversation_id is not None:
        return f"chat_{conversation_id}"
    return None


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


def _broadcast_chat_signal(user_ids, payload):
    """Fan a lightweight chat signal out to each recipient's ``user_<id>``
    group (Phase G / G1).

    Mirrors ``_broadcast_ws``'s channel-layer style and best-effort contract,
    but deliberately does NOT touch ``Notification``: C11's rule stands — a
    chat message never writes a row. This frame exists purely so the client's
    unread state (inbox badge, conversation list) updates the instant a
    message arrives, even when the recipient is nowhere near the ChatScreen's
    ``ws/chat/<id>/`` socket.

    It rides the same ``notify.event`` channel-layer type the ``UserConsumer``
    already relays verbatim, so no consumer change is needed and unknown
    payload ``type``s are simply forwarded to the client (which tolerates
    them).
    """
    try:
        from asgiref.sync import async_to_sync
        from channels.layers import get_channel_layer

        channel_layer = get_channel_layer()
        if channel_layer is None:
            return

        for user_id in user_ids:
            async_to_sync(channel_layer.group_send)(
                f"user_{user_id}",
                {"type": "notify.event", "payload": payload},
            )
    except Exception:  # pragma: no cover - realtime is non-critical
        logger.exception("Failed to broadcast chat signal over websocket")


def push(user, title, body, data=None):
    """Persist an in-app notification and fan it out to the user's devices.

    Three delivery channels, all best-effort except persistence:
      1. Persist an in-app Notification row (source of truth).
      2. Broadcast it live over the user's websocket (instant in-app update).
      3. Send an FCM push to the user's registered devices (background push).

    Returns the persisted ``Notification``. Both the websocket broadcast and
    the FCM send are deferred until the surrounding DB transaction commits
    (``transaction.on_commit``), so the client's auto-refresh never races
    ahead of the data it's fetching, and run immediately when there's no open
    transaction (e.g. chat messages). The FCM send additionally never blocks
    this call: it's handed to a bounded background executor at commit time.

    The FCM wire payload is built here as an explicit allowlist of keys, NOT
    a passthrough of the internal ``data`` dict: it takes ``type`` (also what
    the websocket frame and notifications API use — kept as-is, NOT renamed),
    adds ``route`` (deep link) and ``notification_id`` (this row's id, so the
    client can reconcile read-state), and carries over ``job_id`` /
    ``conversation_id``. Any other key in ``data`` (e.g. ``day_id``) is
    intentionally never rebuilt onto the wire. ``None``-valued keys (e.g.
    ``job_id`` on a chat push) are dropped by ``_send_fcm_chunk``'s
    stringification filter, so they never leak onto the wire as ``"None"``.
    """
    data = data or {}
    notification = Notification.objects.create(
        user=user, title=title, body=body, data=data
    )
    tokens = _active_tokens(user)
    kind = data.get("type")
    job_id = data.get("job_id")
    conversation_id = data.get("conversation_id")
    fcm_data = {
        "type": kind,
        "route": _route_for(kind, job_id=job_id, conversation_id=conversation_id),
        "notification_id": notification.id,
        "job_id": job_id,
        "conversation_id": conversation_id,
    }
    badge = Notification.objects.filter(user=user, read_at__isnull=True).count()
    # WS broadcast + in-app row always fire; only the OS push honours the
    # per-category mute switch (Phase F / GB2).
    transaction.on_commit(lambda: _broadcast_ws(notification))
    if _push_allowed(user, kind):
        transaction.on_commit(lambda: _dispatch_fcm(
            tokens, title, body, fcm_data,
            collapse_key=_collapse_key_for(kind, conversation_id),
            channel_id=_channel_for_kind(kind),
            badge=badge,
        ))
    return notification


# --- event helpers ------------------------------------------------------
def _push_chat_message(participant, conversation, text):
    """One participant's FCM push for one chat message.

    Chat writes no ``Notification`` row (C11) — this is the OS-push leg only.
    Split out from ``notify_new_message``'s loop so ``tokens``/``fcm_data``
    are fresh locals per call, avoiding the classic late-binding closure-over-
    loop-variable bug that would arise from building the ``on_commit`` lambda
    directly inside a ``for participant in ...`` loop.
    """
    # The per-category mute gates the OS push ONLY. The in-app ``ws/user/``
    # chat signal (see ``_broadcast_chat_signal``) is sent regardless, because
    # it drives unread state rather than an OS notification (Phase F / GB2 +
    # Phase G / G1).
    if not _push_allowed(participant, "chat"):
        return
    tokens = _active_tokens(participant)
    kind = "chat"
    fcm_data = {
        "type": kind,
        "route": _route_for(kind, conversation_id=conversation.id),
        "conversation_id": conversation.id,
        "job_id": conversation.job_id,
        # Deliberately no "notification_id" — no Notification row backs a
        # chat push (see notify_new_message docstring); the client's chat
        # read state reconciles via the conversation's own message
        # read-receipts (chat-v2 / C16 read-model workstream), not via
        # Notification.id.
    }
    transaction.on_commit(lambda: _dispatch_fcm(
        tokens, "New message", text, fcm_data,
        collapse_key=_collapse_key_for(kind, conversation.id),
        channel_id=_channel_for_kind(kind),
        badge=None,  # No accurate cross-conversation unread count is
                     # available from this workstream post-row-removal;
                     # left unset rather than wrong. The C16 read-model
                     # workstream's per-conversation unread counts are the
                     # intended badge source (spec §6.2) and should feed
                     # this parameter in a later change, not invented here.
    ))


def notify_new_message(message):
    """Row-less realtime for chat: no ``Notification`` row (C11's locked
    contract #5 stands), but two live legs per recipient —

      1. A lightweight ``chat_message`` frame on the recipient's ``ws/user/``
         group (Phase G / G1), so their unread badge / inbox updates the
         instant a message lands, wherever they are in the app. Always sent:
         a muted "chat" category gates the OS push only, never this in-app
         signal.
      2. A collapsing FCM push (``_push_chat_message``), honouring the mute.

    Every other event kind still goes through ``push()`` and keeps all three
    delivery channels including the persisted row; chat remains the one
    deliberate divergence (no row).

    Both send paths funnel through here — the REST ``POST /messages/``
    (``chat.views.MessageListCreateView.create``) and the websocket
    (``chat.consumers.ChatConsumer._save_message``) — so both emit the frame.

    The message body itself is still delivered live to an already-open chat
    screen by ``ChatConsumer``'s per-conversation group
    (``chat_<conversation_id>``); that path is untouched here.
    """
    convo = message.conversation
    recipients = list(convo.participants.exclude(id=message.sender_id))
    recipient_ids = [participant.id for participant in recipients]
    signal = {
        "type": "chat_message",
        "conversation_id": convo.id,
        "message_id": message.id,
        "sender_id": message.sender_id,
        "preview": message.text[:80],
        "created_at": message.created_at.isoformat(),
    }
    # Deferred to commit (like every other broadcast in this module) so the
    # client's follow-up unread fetch can never outrun the row it's counting.
    transaction.on_commit(lambda: _broadcast_chat_signal(recipient_ids, signal))
    for participant in recipients:
        _push_chat_message(participant, convo, message.text[:120])


def notify_application_received(job, worker):
    push(
        job.hirer.user,
        title="New applicant",
        body=f"A worker applied to '{job.title}'.",
        data={"type": "application", "job_id": job.id},
    )


def _newest_assigned_worker(job):
    """The worker of the most recently created live assignment on a job.

    A job can carry several ``JobAssignment`` rows; ``Job.worker`` only mirrors
    the FIRST one, so it is useless for "who just joined". Callers that attach a
    worker notify immediately afterwards, which makes the newest assignment the
    one they mean. Falls back to the legacy mirror for pre-assignment rows.
    """
    from jobs.models import JobAssignment

    assignment = (
        job.assignments.exclude(status=JobAssignment.Status.CANCELLED)
        .select_related("worker__user")
        .order_by("-attached_at", "-id")
        .first()
    )
    if assignment is not None:
        return assignment.worker
    return job.worker if job.worker_id else None


def notify_worker_attached(job, worker_profile=None):
    """Tell a worker they were picked for the job.

    ``worker_profile`` names WHICH worker (a crew job attaches several, one at
    a time). Omitted, it resolves to the job's newest live assignment — what
    ``jobs.services.attach_worker`` means when it calls this right after
    creating that assignment — so existing callers stay correct unchanged.
    """
    if worker_profile is None:
        worker_profile = _newest_assigned_worker(job)
    if worker_profile is None:
        return
    push(
        worker_profile.user,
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


def notify_worker_left(job, worker_profile, *, reason=""):
    """A hired worker left the job (``jobs.services.leave_job``).

    The hirer needs to know the slot reopened so they can hire a replacement —
    exactly the situation ``offer_declined`` already covers on the client
    (offers channel, job deep link, "find someone else" icon), so this reuses
    that kind rather than inventing one the app would not recognise.
    """
    name = worker_profile.user.get_full_name() or worker_profile.user.phone
    body = f"{name} left '{job.title}'. You can hire someone else."
    if reason:
        body = f"{body} Reason: {reason}"
    push(
        job.hirer.user,
        title="Worker left the job",
        body=body[:255],
        data={"type": "offer_declined", "job_id": job.id},
    )


def notify_day_submitted(job_day, *, with_proof=True):
    """Worker submitted a day for confirmation (with or without a photo).

    Tells the hirer to review/confirm so commission can be captured. The body
    NAMES the submitting worker, resolved through the day's own ASSIGNMENT
    (like ``notify_day_confirmed``): a crew job has one day track per worker,
    so an anonymous "The worker ..." would push N indistinguishable "please
    confirm" notifications. Legacy days with no assignment fall back to the
    ``Job.worker`` mirror.
    """
    job = job_day.job
    assignment = job_day.assignment if job_day.assignment_id else None
    worker_profile = assignment.worker if assignment else (
        job.worker if job.worker_id else None
    )
    who = (
        (worker_profile.user.get_full_name() or worker_profile.user.phone)
        if worker_profile is not None else "The worker"
    )
    detail = "uploaded proof for" if with_proof else "marked done"
    push(
        job.hirer.user,
        title="Work submitted",
        body=f"{who} {detail} Day {job_day.day_index} of "
             f"'{job.title}'. Please confirm."[:255],
        data={"type": "day_submitted", "job_id": job.id,
              "day_id": job_day.id},
    )


def notify_day_confirmed(job_day):
    """Tell the worker whose day it is — days belong to an ASSIGNMENT, so on a
    crew job each worker has their own track and ``Job.worker`` (the first
    assignment's mirror) would notify the wrong person. Legacy days with no
    assignment still fall back to the mirror."""
    job = job_day.job
    assignment = job_day.assignment if job_day.assignment_id else None
    worker_profile = assignment.worker if assignment else (
        job.worker if job.worker_id else None
    )
    if worker_profile is None:
        return
    push(
        worker_profile.user,
        title="Work confirmed",
        body=f"Day {job_day.day_index} of '{job.title}' was confirmed.",
        data={"type": "day_confirmed", "job_id": job.id},
    )
