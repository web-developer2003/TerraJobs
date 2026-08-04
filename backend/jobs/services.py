"""Job lifecycle orchestration.

These functions are the only sanctioned way to move a job through its states.
They wire the lifecycle to the wallet:

    attach_worker  -> RESERVE commission for all days
    confirm_day    -> CAPTURE that day's commission
    cancel_job     -> RELEASE all uncaptured commission

Each money-moving step uses a deterministic idempotency `reference`, so retries
(e.g. a flaky mobile network re-sending a request) never double-charge.
"""
from datetime import timedelta

from django.conf import settings
from django.db import transaction
from django.utils import timezone

from wallet import ledger_math, services as wallet_services

from .exceptions import JobError
from .models import (
    CANCELLABLE,
    Job,
    JobApplication,
    JobAssignment,
    JobDay,
    JobStatus,
)


def post_job(*, hirer, category, title, description="", city="", district="",
             address="", days=1, workers_needed=1, scheduled_start_date=None,
             latitude=None, longitude=None, estimated_budget=None) -> Job:
    if days < 1:
        raise JobError("A job must be at least one full day")
    # Headcount is set at posting time and editable later via
    # set_workers_needed(); a job always needs at least one worker.
    workers_needed = 1 if workers_needed is None else int(workers_needed)
    if workers_needed < 1:
        raise JobError("A job needs at least one worker")
    job = Job.objects.create(
        hirer=hirer, category=category, title=title, description=description,
        city=city, district=district, address=address, days=days,
        workers_needed=workers_needed,
        scheduled_start_date=scheduled_start_date,
        latitude=latitude, longitude=longitude,
        estimated_budget=estimated_budget,
    )
    hirer.jobs_posted = (hirer.jobs_posted or 0) + 1
    hirer.save(update_fields=["jobs_posted"])
    return job


def apply_to_job(*, job, worker_profile, message="") -> JobApplication:
    if job.status != JobStatus.POSTED:
        raise JobError("Job is not open for applications")
    ok, reason = wallet_services.can_accept_job(
        worker_profile,
        _quote_commission_total(job, worker_profile),
    )
    if not ok:
        raise JobError(f"Cannot apply: {reason}")
    application, created = JobApplication.objects.get_or_create(
        job=job, worker=worker_profile,
        defaults={"message": message},
    )
    if created:
        from notifications.services import notify_application_received
        notify_application_received(job, worker_profile)
    return application


def _quote_commission_total(job, worker_profile):
    rate = wallet_services.commission_rate_for(worker_profile)
    per_day = ledger_math.commission_for(worker_profile.daily_rate, 1, rate)
    return per_day * job.days


@transaction.atomic
def offer_to_worker(*, job, worker_profile) -> "JobApplication":
    """Hirer offers a job to a specific worker. Worker must have already applied.

    No money moves yet. The application transitions to OFFERED, the worker is
    notified, and the hirer waits for an accept/decline. A job may need several
    workers, so several applications can sit OFFERED at once (over-offering
    beyond the remaining slots is allowed — `accept_offer` decides who actually
    lands a slot under a row lock).
    """
    job = Job.objects.select_for_update().get(pk=job.pk)
    if job.status != JobStatus.POSTED:
        raise JobError(f"Cannot offer a {job.status} job")

    application = JobApplication.objects.select_for_update().filter(
        job=job, worker=worker_profile
    ).first()
    if application is None:
        raise JobError("Worker has not applied to this job")
    if application.status == JobApplication.Status.ACCEPTED:
        raise JobError("Application already accepted")

    application.status = JobApplication.Status.OFFERED
    application.save(update_fields=["status"])

    from notifications.services import notify_offer_received
    notify_offer_received(job, worker_profile)
    return application


@transaction.atomic
def decline_offer(*, job, worker_profile, by_hirer=False) -> "JobApplication":
    """Worker declines an offer (or hirer rescinds it). Job stays POSTED.

    Application returns to APPLIED so the worker can be re-offered later, or
    the hirer can pick someone else.
    """
    application = JobApplication.objects.select_for_update().filter(
        job=job, worker=worker_profile,
    ).first()
    if application is None:
        raise JobError("Application not found")
    if application.status != JobApplication.Status.OFFERED:
        raise JobError(f"Cannot decline a {application.status} application")

    application.status = (
        JobApplication.Status.DECLINED if not by_hirer
        else JobApplication.Status.APPLIED
    )
    application.save(update_fields=["status"])

    from notifications.services import (
        notify_offer_declined,
        notify_offer_rescinded,
    )
    if not by_hirer:
        notify_offer_declined(job, worker_profile)
    else:
        notify_offer_rescinded(job, worker_profile)
    return application


@transaction.atomic
def accept_offer(*, job, worker_profile, scheduled_start_date=None) -> Job:
    """Worker accepts an open offer. Triggers the actual attach (money + days)."""
    application = JobApplication.objects.select_for_update().filter(
        job=job, worker=worker_profile,
    ).first()
    if application is None:
        raise JobError("Application not found")
    if application.status != JobApplication.Status.OFFERED:
        raise JobError(
            f"Cannot accept a {application.status} application — "
            "no open offer for this worker"
        )

    # One active job per worker at a time.
    if _worker_has_active_job(worker_profile, exclude_job_pk=job.pk):
        raise JobError(
            "You're already on another active job. Finish it (or cancel) "
            "before accepting a new one."
        )

    # The existing attach_worker handles money + day rows + final status flips.
    job = attach_worker(
        job=job, worker_profile=worker_profile,
        scheduled_start_date=scheduled_start_date,
    )

    from notifications.services import notify_offer_accepted
    notify_offer_accepted(job, worker_profile)
    return job


ACTIVE_JOB_STATUSES = {
    JobStatus.ATTACHED,
    JobStatus.IN_PROGRESS,
    JobStatus.PROOF_UPLOADED,
}

# An assignment is "active" (occupies the worker) until it reaches a terminal
# state (COMPLETED or CANCELLED).
ACTIVE_ASSIGNMENT_STATUSES = {
    JobAssignment.Status.ATTACHED,
    JobAssignment.Status.IN_PROGRESS,
    JobAssignment.Status.PROOF_UPLOADED,
}


def _worker_has_active_job(worker_profile, exclude_job_pk=None) -> bool:
    """A worker can apply to many jobs but hold only one active assignment.

    Queried via JobAssignment (the authoritative per-worker record) rather than
    the legacy Job.worker mirror, so it is correct for multi-worker jobs too.
    """
    qs = JobAssignment.objects.filter(
        worker=worker_profile, status__in=ACTIVE_ASSIGNMENT_STATUSES,
    )
    if exclude_job_pk is not None:
        qs = qs.exclude(job_id=exclude_job_pk)
    return qs.exists()


@transaction.atomic
def attach_worker(*, job, worker_profile, scheduled_start_date=None) -> Job:
    """Attach one worker: lock their price, reserve their commission, create
    their day rows — as a JobAssignment. A job may need several workers.

    Direct attach (no offer/accept handshake). Kept for backward compatibility
    and admin use; the normal flow now goes through offer_to_worker + accept_offer.

    The whole thing runs under a row lock on the Job so concurrent accepts
    serialize: each sees the up-to-date fill count and only the accept that
    takes the final slot flips the job to ATTACHED and rejects the leftovers.
    """
    job = Job.objects.select_for_update().get(pk=job.pk)
    if job.status != JobStatus.POSTED:
        raise JobError(f"Cannot attach a worker to a {job.status} job")

    # Guard against attaching the same worker twice (idempotency / double-tap).
    already = job.assignments.exclude(
        status=JobAssignment.Status.CANCELLED
    ).filter(worker=worker_profile).exists()
    if already:
        raise JobError("This worker is already attached to this job.")

    filled = job.assignments.exclude(
        status=JobAssignment.Status.CANCELLED
    ).count()
    if filled >= job.workers_needed:
        raise JobError("This job already has all the workers it needs.")

    if _worker_has_active_job(worker_profile, exclude_job_pk=job.pk):
        raise JobError(
            "This worker is already on another active job. "
            "They can finish or cancel that one before taking this one."
        )

    rate = worker_profile.daily_rate
    if rate is None or rate <= 0:
        raise JobError("Worker has not set a daily rate")

    commission_rate = wallet_services.commission_rate_for(worker_profile)
    per_day = ledger_math.commission_for(rate, 1, commission_rate)
    total = per_day * job.days

    ok, reason = wallet_services.can_accept_job(worker_profile, total)
    if not ok:
        raise JobError(f"Cannot attach worker: {reason}")

    if scheduled_start_date is not None:
        job.scheduled_start_date = scheduled_start_date

    now = timezone.now()
    assignment = JobAssignment.objects.create(
        job=job,
        worker=worker_profile,
        status=JobAssignment.Status.ATTACHED,
        daily_rate_locked=rate,
        commission_rate_locked=commission_rate,
        commission_per_day=per_day,
        commission_total=total,
        attached_at=now,
    )

    # Reserve THIS worker's own commission into THEIR OWN wallet, keyed on the
    # assignment so N workers never collide on the reference.
    wallet = worker_profile.user.wallet
    wallet_services.reserve_commission(
        wallet, total, job=job,
        reference=f"reserve-assignment-{assignment.pk}",
    )

    # This assignment's own day track (each worker works the full `job.days`).
    start = job.scheduled_start_date
    for i in range(1, job.days + 1):
        JobDay.objects.create(
            job=job,
            assignment=assignment,
            day_index=i,
            date=(start + timedelta(days=i - 1)) if start else None,
            commission_amount=per_day,
        )

    # Accept this worker's application (do NOT touch other applicants yet — the
    # job may still be filling other slots).
    JobApplication.objects.filter(job=job, worker=worker_profile).update(
        status=JobApplication.Status.ACCEPTED
    )

    # Mirror the FIRST assignment onto the Job for back-compat.
    if job.worker_id is None:
        job.worker = worker_profile
        job.daily_rate_locked = rate
        job.commission_rate_locked = commission_rate
        job.commission_per_day = per_day
        job.commission_total = total

    # Fill logic: stay POSTED until every slot is taken, then flip to ATTACHED
    # and reject the remaining open applications.
    filled = job.assignments.exclude(
        status=JobAssignment.Status.CANCELLED
    ).count()
    if filled >= job.workers_needed:
        job.status = JobStatus.ATTACHED
        if job.attached_at is None:
            job.attached_at = now
        JobApplication.objects.filter(
            job=job,
            status__in=[
                JobApplication.Status.APPLIED,
                JobApplication.Status.OFFERED,
            ],
        ).update(status=JobApplication.Status.REJECTED)
    job.save()

    from notifications.services import notify_worker_attached
    notify_worker_attached(job)
    return job


@transaction.atomic
def set_workers_needed(*, job, workers_needed) -> Job:
    """Edit the headcount while the job is still filling.

    Only allowed while POSTED or (fully) ATTACHED — once work has started the
    crew is fixed. Cannot drop below the number already attached. Raising it on
    a full/ATTACHED job reopens the job to POSTED so the new slots can fill;
    lowering it to exactly the attached count closes a POSTED job to ATTACHED.
    """
    job = Job.objects.select_for_update().get(pk=job.pk)
    if workers_needed is None or int(workers_needed) < 1:
        raise JobError("A job needs at least one worker")
    workers_needed = int(workers_needed)

    if job.status not in {JobStatus.POSTED, JobStatus.ATTACHED}:
        raise JobError(f"Cannot change headcount on a {job.status} job")

    filled = job.assignments.exclude(
        status=JobAssignment.Status.CANCELLED
    ).count()
    if workers_needed < filled:
        raise JobError(
            f"Cannot reduce headcount below the {filled} worker(s) already "
            "attached."
        )

    job.workers_needed = workers_needed
    update_fields = ["workers_needed", "status"]
    if filled >= workers_needed:
        # Closing the job here is the exact inverse of the attach that takes
        # the final slot, so it must do everything attach_worker does on the
        # way to ATTACHED: stamp attached_at (clients serialize it, and a null
        # one on an ATTACHED job is a lie) and reject the still-open
        # applications (otherwise workers keep offers they can never accept and
        # the hirer keeps seeing phantom open_offers).
        job.status = JobStatus.ATTACHED
        if job.attached_at is None:
            job.attached_at = timezone.now()
            update_fields.append("attached_at")
        JobApplication.objects.filter(
            job=job,
            status__in=[
                JobApplication.Status.APPLIED,
                JobApplication.Status.OFFERED,
            ],
        ).update(status=JobApplication.Status.REJECTED)
    else:
        # Still slots to fill -> the job is (re)open.
        job.status = JobStatus.POSTED
    job.save(update_fields=update_fields)
    return job


def start_job(*, job) -> Job:
    if job.status != JobStatus.ATTACHED:
        raise JobError("Only an attached job can be started")
    job.status = JobStatus.IN_PROGRESS
    job.save(update_fields=["status"])
    return job


def mark_proof_uploaded(*, job_day, with_proof=True) -> JobDay:
    """Worker submits this day for confirmation; start the auto-confirm clock.

    `with_proof` only affects the hirer-facing copy: a worker can either upload
    photo proof or simply mark the day done (not every job has a photo). Either
    way the day moves to PROOF_UPLOADED and the hirer is asked to confirm.
    """
    job = job_day.job
    assignment = job_day.assignment
    # Gate on the WORKER's own assignment state (per-worker), so one worker's
    # progress is independent of the others'.
    active = {
        JobAssignment.Status.ATTACHED,
        JobAssignment.Status.IN_PROGRESS,
        JobAssignment.Status.PROOF_UPLOADED,
    }
    if assignment is not None and assignment.status not in active:
        raise JobError(
            f"Cannot submit work for a {assignment.status} assignment")
    if job_day.status == JobDay.Status.CONFIRMED:
        raise JobError("Day already confirmed")

    hours = settings.TERRAJOBS["AUTO_CONFIRM_HOURS"]
    now = timezone.now()
    job_day.status = JobDay.Status.PROOF_UPLOADED
    job_day.proof_uploaded_at = now
    job_day.auto_confirm_deadline = now + timedelta(hours=hours)
    job_day.save(update_fields=[
        "status", "proof_uploaded_at", "auto_confirm_deadline",
    ])

    # Advance THIS assignment (not the whole job) to PROOF_UPLOADED.
    if assignment is not None and assignment.status in {
        JobAssignment.Status.ATTACHED, JobAssignment.Status.IN_PROGRESS,
    }:
        assignment.status = JobAssignment.Status.PROOF_UPLOADED
        assignment.save(update_fields=["status"])

    # Mirror onto the Job for back-compat (serializers/tests read job.status).
    if job.status in {JobStatus.ATTACHED, JobStatus.IN_PROGRESS}:
        job.status = JobStatus.PROOF_UPLOADED
        job.save(update_fields=["status"])

    from notifications.services import notify_day_submitted
    notify_day_submitted(job_day, with_proof=with_proof)
    return job_day


@transaction.atomic
def confirm_day(*, job_day, automatic=False) -> JobDay:
    """Hirer confirms a day's work (or auto-confirm) -> capture commission."""
    job_day = JobDay.objects.select_for_update().get(pk=job_day.pk)
    if job_day.status == JobDay.Status.CONFIRMED or job_day.captured:
        return job_day  # idempotent
    if job_day.status not in {JobDay.Status.PROOF_UPLOADED,
                              JobDay.Status.PENDING}:
        raise JobError(f"Cannot confirm a {job_day.status} day")

    job = job_day.job
    assignment = job_day.assignment
    if assignment is None:
        # Orphan legacy day (worker deleted → Job.worker NULL → backfill skipped
        # it). Nothing to capture into; fail cleanly rather than AttributeError.
        raise JobError("This day is not linked to a worker assignment.")
    # Capture this day's commission from THE DAY'S OWN worker wallet.
    wallet = assignment.worker.user.wallet
    wallet_services.capture_commission(
        wallet, job_day.commission_amount, job=job,
        reference=f"capture-day-{job_day.pk}",
    )
    now = timezone.now()
    job_day.status = JobDay.Status.CONFIRMED
    job_day.captured = True
    job_day.confirmed_at = now
    job_day.confirmed_automatically = automatic
    job_day.save(update_fields=[
        "status", "captured", "confirmed_at", "confirmed_automatically",
    ])

    from notifications.services import notify_day_confirmed
    notify_day_confirmed(job_day)

    _complete_if_done(assignment)
    return job_day


def _complete_if_done(assignment: JobAssignment) -> None:
    """Per-worker completion.

    An assignment COMPLETES once all ITS days are confirmed or released; that
    bumps only THAT worker's jobs_completed. The Job completes only when EVERY
    non-cancelled assignment is complete — one worker finishing does not finish
    the job.
    """
    if assignment.status == JobAssignment.Status.COMPLETED:
        return  # idempotent
    open_days = assignment.days.exclude(
        status__in=[JobDay.Status.CONFIRMED, JobDay.Status.RELEASED]
    ).exists()
    if open_days:
        return

    now = timezone.now()
    assignment.status = JobAssignment.Status.COMPLETED
    assignment.completed_at = now
    assignment.save(update_fields=["status", "completed_at"])
    worker = assignment.worker
    worker.jobs_completed = (worker.jobs_completed or 0) + 1
    worker.save(update_fields=["jobs_completed"])

    # Complete the JOB only when it is fully staffed (every slot filled) AND
    # all non-cancelled assignments are complete. Without the headcount gate an
    # underfilled multi-worker job (e.g. 1 of 2 attached, still POSTED) would
    # complete the moment the lone worker finishes — permanently locking the
    # empty slot, since attach_worker only accepts workers while POSTED.
    job = assignment.job
    active = job.assignments.exclude(status=JobAssignment.Status.CANCELLED)
    unfinished = active.exclude(
        status=JobAssignment.Status.COMPLETED
    ).exists()
    if active.count() >= job.workers_needed and not unfinished:
        job.status = JobStatus.COMPLETED
        job.completed_at = now
        job.save(update_fields=["status", "completed_at"])


@transaction.atomic
def cancel_job(*, job, by_user=None, reason="") -> Job:
    """Cancel a job; release each worker's own uncaptured commission.

    Every still-running assignment gets its remaining reserve (its own
    commission_total minus what it already captured) released back into that
    worker's OWN wallet, keyed per-assignment so retries never double-refund.
    Already-completed assignments are left as they are.
    """
    job = Job.objects.select_for_update().get(pk=job.pk)
    if job.status not in CANCELLABLE:
        raise JobError(f"A {job.status} job cannot be cancelled")

    running = job.assignments.exclude(status__in=[
        JobAssignment.Status.CANCELLED, JobAssignment.Status.COMPLETED,
    ])
    for assignment in running:
        if assignment.commission_total:
            remaining = (
                assignment.commission_total
                - (assignment.commission_captured or 0)
            )
            if remaining > 0:
                wallet = assignment.worker.user.wallet
                wallet_services.release_commission(
                    wallet, remaining, job=job,
                    reference=f"release-cancel-assignment-{assignment.pk}",
                )
        assignment.days.exclude(status=JobDay.Status.CONFIRMED).update(
            status=JobDay.Status.RELEASED
        )
        assignment.status = JobAssignment.Status.CANCELLED
        assignment.save(update_fields=["status"])

    job.status = JobStatus.CANCELLED
    job.cancelled_at = timezone.now()
    job.cancellation_reason = reason
    job.save(update_fields=["status", "cancelled_at", "cancellation_reason"])
    return job


@transaction.atomic
def leave_job(*, job, worker_profile, reason="") -> Job:
    """ONE worker walks off the job; everyone else carries on.

    This is the worker's counterpart to the hirer's `cancel_job`. Cancelling
    ends EVERY assignment, so on a crew job one worker leaving must never go
    through it — that would wipe out the other workers' remaining paid days.
    Here only the leaver's own assignment is cancelled:

      * their own remaining reserve (their commission_total minus what they
        already captured) is released back into THEIR OWN wallet, keyed
        per-assignment so a retry never double-refunds,
      * their non-CONFIRMED days are RELEASED; confirmed days stay confirmed
        and captured — commission already earned is not refunded,
      * the slot is freed: a job that was ATTACHED/IN_PROGRESS drops back to
        POSTED so the hirer can hire a replacement,
      * the legacy `Job.worker`/`*_locked` mirror re-points at the remaining
        first live assignment, or is cleared when nobody is left.
    """
    job = Job.objects.select_for_update().get(pk=job.pk)
    assignment = job.assignments.filter(worker=worker_profile).exclude(
        status__in=[
            JobAssignment.Status.CANCELLED,
            JobAssignment.Status.COMPLETED,
        ]
    ).first()
    if assignment is None:
        raise JobError("You are not currently working on this job.")

    if assignment.commission_total:
        remaining = (
            assignment.commission_total
            - (assignment.commission_captured or 0)
        )
        if remaining > 0:
            wallet_services.release_commission(
                worker_profile.user.wallet, remaining, job=job,
                reference=f"release-leave-assignment-{assignment.pk}",
            )
    assignment.days.exclude(status=JobDay.Status.CONFIRMED).update(
        status=JobDay.Status.RELEASED
    )
    assignment.status = JobAssignment.Status.CANCELLED
    assignment.save(update_fields=["status"])

    # Their hire is over: the application stops reading ACCEPTED (which would
    # both show the leaver as hired on the client and block a re-offer).
    JobApplication.objects.filter(
        job=job, worker=worker_profile,
        status=JobApplication.Status.ACCEPTED,
    ).update(status=JobApplication.Status.WITHDRAWN)

    # COMPLETED assignments still occupy their slot — only cancelled ones free
    # one up, which is exactly what `exclude(CANCELLED)` counts here and in
    # attach_worker.
    live = list(
        job.assignments.exclude(status=JobAssignment.Status.CANCELLED)
        .select_related("worker")
        .order_by("attached_at", "id")
    )
    if (job.status in {JobStatus.ATTACHED, JobStatus.IN_PROGRESS}
            and len(live) < job.workers_needed):
        job.status = JobStatus.POSTED

    primary = live[0] if live else None
    if primary is None:
        # Nobody left: the job must look genuinely unstaffed again.
        job.worker = None
        job.daily_rate_locked = None
        job.commission_rate_locked = None
        job.commission_per_day = None
        job.commission_total = None
    else:
        job.worker = primary.worker
        job.daily_rate_locked = primary.daily_rate_locked
        job.commission_rate_locked = primary.commission_rate_locked
        job.commission_per_day = primary.commission_per_day
        job.commission_total = primary.commission_total
    job.save()

    from notifications.services import notify_worker_left
    notify_worker_left(job, worker_profile, reason=reason)
    return job


def run_auto_confirmations(now=None) -> int:
    """Confirm any day whose hirer let the auto-confirm deadline pass.
    Returns the number of days auto-confirmed. Call from a cron / Celery beat.
    """
    now = now or timezone.now()
    due = JobDay.objects.filter(
        status=JobDay.Status.PROOF_UPLOADED,
        auto_confirm_deadline__lte=now,
    )
    count = 0
    for job_day in due:
        confirm_day(job_day=job_day, automatic=True)
        count += 1
    return count
