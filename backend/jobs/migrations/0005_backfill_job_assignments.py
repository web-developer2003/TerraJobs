"""Backfill JobAssignment for every legacy single-worker job.

Before multi-worker, a job's single hired worker lived on `Job.worker` plus the
scalar lock fields, and its `JobDay`s had no `assignment`. This migration makes
each such job carry exactly one `JobAssignment` (copying the scalars + timing +
a status derived from the job) and reassigns that job's existing `JobDay`s to
it. `workers_needed` stays 1 for these. Idempotent and reversible.
"""
from django.db import migrations


# Map a legacy Job.status onto the assignment's own status. Only jobs that have
# a worker are touched (EXPIRED/POSTED-without-worker never match the filter).
def _assignment_status_for(job_status):
    mapping = {
        "completed": "completed",
        "cancelled": "cancelled",
        "proof_uploaded": "proof_uploaded",
        "in_progress": "in_progress",
        # attached, disputed (contested but ongoing) and anything else with a
        # worker resolve to the baseline attached state.
    }
    return mapping.get(job_status, "attached")


def backfill(apps, schema_editor):
    Job = apps.get_model("jobs", "Job")
    JobAssignment = apps.get_model("jobs", "JobAssignment")
    JobDay = apps.get_model("jobs", "JobDay")

    for job in Job.objects.filter(worker__isnull=False):
        assignment = JobAssignment.objects.filter(
            job=job, worker=job.worker
        ).first()
        if assignment is None:
            assignment = JobAssignment.objects.create(
                job=job,
                worker=job.worker,
                status=_assignment_status_for(job.status),
                daily_rate_locked=job.daily_rate_locked,
                commission_rate_locked=job.commission_rate_locked,
                commission_per_day=job.commission_per_day,
                commission_total=job.commission_total,
                attached_at=job.attached_at,
                completed_at=job.completed_at,
            )
        # Reassign only this job's still-unassigned days (idempotent).
        JobDay.objects.filter(job=job, assignment__isnull=True).update(
            assignment=assignment
        )


def unbackfill(apps, schema_editor):
    """Detach the days and drop the assignments this migration created."""
    JobAssignment = apps.get_model("jobs", "JobAssignment")
    JobDay = apps.get_model("jobs", "JobDay")
    JobDay.objects.filter(assignment__isnull=False).update(assignment=None)
    JobAssignment.objects.all().delete()


class Migration(migrations.Migration):

    dependencies = [
        ("jobs", "0004_job_workers_needed_jobassignment_and_more"),
    ]

    operations = [
        migrations.RunPython(backfill, unbackfill),
    ]
