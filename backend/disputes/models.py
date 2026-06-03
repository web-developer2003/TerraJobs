"""Disputes: the rare case where a hirer and worker disagree about whether the
work was done. An admin reviews the chat + proof photos and resolves it. This
is the one place the platform still plays the 'Telegram admin' arbitration
role. Opening a dispute moves the job to DISPUTED and pauses auto-confirm."""
from django.conf import settings
from django.db import models


class Dispute(models.Model):
    class Status(models.TextChoices):
        OPEN = "open", "Open"
        RESOLVED_FOR_WORKER = "resolved_worker", "Resolved for worker"
        RESOLVED_FOR_HIRER = "resolved_hirer", "Resolved for hirer"
        REJECTED = "rejected", "Rejected"

    job = models.ForeignKey(
        "jobs.Job", on_delete=models.CASCADE, related_name="disputes"
    )
    opened_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="disputes_opened",
    )
    reason = models.TextField()
    status = models.CharField(
        max_length=20, choices=Status.choices, default=Status.OPEN
    )
    resolution = models.TextField(blank=True)
    resolved_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True,
        blank=True, related_name="disputes_resolved",
    )
    created_at = models.DateTimeField(auto_now_add=True)
    resolved_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]

    @property
    def is_open(self) -> bool:
        return self.status == self.Status.OPEN

    def __str__(self) -> str:
        return f"Dispute on Job #{self.job_id} [{self.status}]"
