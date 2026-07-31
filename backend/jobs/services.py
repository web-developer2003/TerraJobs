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
    JobDay,
    JobStatus,
)


def post_job(*, hirer, category, title, description="", city="", district="",
             address="", days=1, scheduled_start_date=None,
             latitude=None, longitude=None, estimated_budget=None) -> Job:
    if days < 1:
        raise JobError("A job must be at least one full day")
    job = Job.objects.create(
        hirer=hirer, category=category, title=title, description=description,
        city=city, district=district, address=address, days=days,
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
    notified, and the hirer waits for an accept/decline. Only one OFFERED
    application can be active per job at a time — call decline_offer first to
    rescind before offering to someone else.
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

    # Allow at most one OFFERED application per job at any time.
    other_offered = JobApplication.objects.filter(
        job=job, status=JobApplication.Status.OFFERED,
    ).exclude(pk=application.pk).exists()
    if other_offered:
        raise JobError(
            "Another worker has an open offer for this job. "
            "Wait for them to respond or rescind that offer first."
        )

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


def _worker_has_active_job(worker_profile, exclude_job_pk=None) -> bool:
    """A worker can apply to many jobs but be ATTACHED to only one at a time."""
    qs = Job.objects.filter(
        worker=worker_profile, status__in=ACTIVE_JOB_STATUSES,
    )
    if exclude_job_pk is not None:
        qs = qs.exclude(pk=exclude_job_pk)
    return qs.exists()


@transaction.atomic
def attach_worker(*, job, worker_profile, scheduled_start_date=None) -> Job:
    """Select a worker, lock the price, reserve commission, create day rows.

    Direct attach (no offer/accept handshake). Kept for backward compatibility
    and admin use; the normal flow now goes through offer_to_worker + accept_offer.
    """
    job = Job.objects.select_for_update().get(pk=job.pk)
    if job.status != JobStatus.POSTED:
        raise JobError(f"Cannot attach a worker to a {job.status} job")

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

    wallet = worker_profile.user.wallet
    wallet_services.reserve_commission(
        wallet, total, job=job, reference=f"reserve-job-{job.pk}"
    )

    if scheduled_start_date is not None:
        job.scheduled_start_date = scheduled_start_date

    job.worker = worker_profile
    job.daily_rate_locked = rate
    job.commission_rate_locked = commission_rate
    job.commission_per_day = per_day
    job.commission_total = total
    job.status = JobStatus.ATTACHED
    job.attached_at = timezone.now()
    job.save()

    start = job.scheduled_start_date
    for i in range(1, job.days + 1):
        JobDay.objects.create(
            job=job,
            day_index=i,
            date=(start + timedelta(days=i - 1)) if start else None,
            commission_amount=per_day,
        )

    # Accept this worker's application, reject the rest.
    JobApplication.objects.filter(job=job, worker=worker_profile).update(
        status=JobApplication.Status.ACCEPTED
    )
    JobApplication.objects.filter(job=job).exclude(
        worker=worker_profile
    ).update(status=JobApplication.Status.REJECTED)

    from notifications.services import notify_worker_attached
    notify_worker_attached(job)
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
    if job.status not in {JobStatus.ATTACHED, JobStatus.IN_PROGRESS,
                          JobStatus.PROOF_UPLOADED}:
        raise JobError(f"Cannot submit work for a {job.status} job")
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
    wallet = job.worker.user.wallet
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

    _complete_if_done(job)
    return job_day


def _complete_if_done(job: Job) -> None:
    """If every day is resolved (confirmed or released), complete the job."""
    open_days = job.work_days.exclude(
        status__in=[JobDay.Status.CONFIRMED, JobDay.Status.RELEASED]
    ).exists()
    if open_days:
        return
    job.status = JobStatus.COMPLETED
    job.completed_at = timezone.now()
    job.save(update_fields=["status", "completed_at"])
    worker = job.worker
    worker.jobs_completed = (worker.jobs_completed or 0) + 1
    worker.save(update_fields=["jobs_completed"])


@transaction.atomic
def cancel_job(*, job, by_user=None, reason="") -> Job:
    """Cancel a job; release any commission not yet captured."""
    job = Job.objects.select_for_update().get(pk=job.pk)
    if job.status not in CANCELLABLE:
        raise JobError(f"A {job.status} job cannot be cancelled")

    if job.worker_id and job.commission_total:
        remaining = job.commission_total - (job.commission_captured or 0)
        if remaining > 0:
            wallet = job.worker.user.wallet
            wallet_services.release_commission(
                wallet, remaining, job=job,
                reference=f"release-cancel-job-{job.pk}",
            )
        job.work_days.exclude(status=JobDay.Status.CONFIRMED).update(
            status=JobDay.Status.RELEASED
        )

    job.status = JobStatus.CANCELLED
    job.cancelled_at = timezone.now()
    job.cancellation_reason = reason
    job.save(update_fields=["status", "cancelled_at", "cancellation_reason"])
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
