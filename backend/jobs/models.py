"""Jobs: the posting, the application, and the per-day work record.

Lifecycle (Job.status)
----------------------
    POSTED        -> open for worker applications, or browse-and-invite
    ATTACHED      -> a worker is selected, price + commission locked & reserved
    IN_PROGRESS   -> work has started
    PROOF_UPLOADED-> at least one day's proof uploaded, awaiting confirmation
    COMPLETED     -> all days confirmed (or auto-confirmed); commission captured
    CANCELLED     -> ended early; uncaptured commission released
    DISPUTED      -> a dispute is open; resolution handled by the disputes app
    EXPIRED       -> posting got no worker in time

Money values are in UZS. The job's *pay* (daily_rate * days) is settled in
CASH/CARD directly between hirer and worker and never touches this system; we
store it only for reference and to compute commission. Only the commission
moves through the wallet.
"""
from django.conf import settings
from django.db import models

from accounts.models import Category, HirerProfile, WorkerProfile


class JobStatus(models.TextChoices):
    POSTED = "posted", "Posted"
    ATTACHED = "attached", "Attached"
    IN_PROGRESS = "in_progress", "In progress"
    PROOF_UPLOADED = "proof_uploaded", "Proof uploaded"
    COMPLETED = "completed", "Completed"
    CANCELLED = "cancelled", "Cancelled"
    DISPUTED = "disputed", "Disputed"
    EXPIRED = "expired", "Expired"


# Statuses from which a job can still be cancelled.
CANCELLABLE = {
    JobStatus.POSTED,
    JobStatus.ATTACHED,
    JobStatus.IN_PROGRESS,
    JobStatus.PROOF_UPLOADED,
}


class Job(models.Model):
    hirer = models.ForeignKey(
        HirerProfile, on_delete=models.CASCADE, related_name="jobs"
    )
    category = models.ForeignKey(
        Category, on_delete=models.PROTECT, related_name="jobs"
    )
    title = models.CharField(max_length=200)
    description = models.TextField(blank=True)

    # Location. Precise address is only exposed to the attached worker (API
    # layer enforces this); the public posting shows city/district only.
    city = models.CharField(max_length=120)
    district = models.CharField(max_length=120, blank=True)
    address = models.CharField(max_length=255, blank=True)
    latitude = models.DecimalField(
        max_digits=9, decimal_places=6, null=True, blank=True
    )
    longitude = models.DecimalField(
        max_digits=9, decimal_places=6, null=True, blank=True
    )

    days = models.PositiveSmallIntegerField(default=1)  # minimum one full day
    scheduled_start_date = models.DateField(null=True, blank=True)

    # Optional budget the hirer expects to pay (UZS). Informational only — the
    # settled pay is daily_rate_locked * days at attach time. Used by the feed
    # price filters and shown on the posting.
    estimated_budget = models.DecimalField(
        max_digits=12, decimal_places=2, null=True, blank=True
    )

    status = models.CharField(
        max_length=16, choices=JobStatus.choices, default=JobStatus.POSTED
    )

    # --- the attached worker and the values LOCKED at attach time ---
    worker = models.ForeignKey(
        WorkerProfile,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="jobs",
    )
    daily_rate_locked = models.DecimalField(
        max_digits=12, decimal_places=2, null=True, blank=True
    )
    commission_rate_locked = models.DecimalField(
        max_digits=4, decimal_places=2, null=True, blank=True
    )
    commission_per_day = models.DecimalField(
        max_digits=12, decimal_places=2, null=True, blank=True
    )
    commission_total = models.DecimalField(
        max_digits=14, decimal_places=2, null=True, blank=True
    )

    cancellation_reason = models.CharField(max_length=255, blank=True)

    created_at = models.DateTimeField(auto_now_add=True)
    attached_at = models.DateTimeField(null=True, blank=True)
    completed_at = models.DateTimeField(null=True, blank=True)
    cancelled_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]

    @property
    def agreed_total_pay(self):
        """Informational: cash the hirer pays the worker (rate * days)."""
        if self.daily_rate_locked is None:
            return None
        return self.daily_rate_locked * self.days

    @property
    def commission_captured(self):
        """Sum of commission already captured across confirmed days."""
        agg = self.work_days.filter(captured=True).aggregate(
            total=models.Sum("commission_amount")
        )
        return agg["total"] or 0

    def __str__(self) -> str:
        return f"Job #{self.pk}: {self.title} [{self.status}]"


class JobApplication(models.Model):
    class Status(models.TextChoices):
        APPLIED = "applied", "Applied"
        OFFERED = "offered", "Offered by hirer"
        ACCEPTED = "accepted", "Accepted by worker"
        DECLINED = "declined", "Declined by worker"
        WITHDRAWN = "withdrawn", "Withdrawn"
        REJECTED = "rejected", "Rejected"

    job = models.ForeignKey(
        Job, on_delete=models.CASCADE, related_name="applications"
    )
    worker = models.ForeignKey(
        WorkerProfile, on_delete=models.CASCADE, related_name="applications"
    )
    message = models.TextField(blank=True)
    status = models.CharField(
        max_length=10, choices=Status.choices, default=Status.APPLIED
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = ("job", "worker")
        ordering = ["created_at"]

    def __str__(self) -> str:
        return f"{self.worker.user.phone} -> Job #{self.job_id} [{self.status}]"


class JobDay(models.Model):
    """One day of a (possibly multi-day) job. Proof and confirmation are
    per-day, so a worker who stops halfway only owes commission for the days
    actually worked and confirmed."""

    class Status(models.TextChoices):
        PENDING = "pending", "Pending"
        PROOF_UPLOADED = "proof_uploaded", "Proof uploaded"
        CONFIRMED = "confirmed", "Confirmed"
        RELEASED = "released", "Released"  # day not worked; commission freed

    job = models.ForeignKey(
        Job, on_delete=models.CASCADE, related_name="work_days"
    )
    day_index = models.PositiveSmallIntegerField()  # 1-based
    date = models.DateField(null=True, blank=True)
    status = models.CharField(
        max_length=16, choices=Status.choices, default=Status.PENDING
    )
    commission_amount = models.DecimalField(max_digits=12, decimal_places=2)
    captured = models.BooleanField(default=False)

    proof_uploaded_at = models.DateTimeField(null=True, blank=True)
    auto_confirm_deadline = models.DateTimeField(null=True, blank=True)
    confirmed_at = models.DateTimeField(null=True, blank=True)
    confirmed_automatically = models.BooleanField(default=False)

    class Meta:
        unique_together = ("job", "day_index")
        ordering = ["job", "day_index"]

    def __str__(self) -> str:
        return f"Job #{self.job_id} day {self.day_index} [{self.status}]"


class JobPhoto(models.Model):
    """Proof photo for a day's work. Clients should capture in-app (camera)
    with a timestamp/location so old photos can't be reused as proof."""

    job_day = models.ForeignKey(
        JobDay, on_delete=models.CASCADE, related_name="photos"
    )
    image = models.ImageField(upload_to="job_proof/%Y/%m/")
    caption = models.CharField(max_length=255, blank=True)
    latitude = models.DecimalField(
        max_digits=9, decimal_places=6, null=True, blank=True
    )
    longitude = models.DecimalField(
        max_digits=9, decimal_places=6, null=True, blank=True
    )
    taken_at = models.DateTimeField(null=True, blank=True)
    uploaded_at = models.DateTimeField(auto_now_add=True)
    uploaded_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True,
        related_name="+",
    )

    def __str__(self) -> str:
        return f"Photo for {self.job_day}"
