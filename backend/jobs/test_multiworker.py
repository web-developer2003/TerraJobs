"""Multi-worker-per-job (JobAssignment) tests — the money-sensitive core.

These pin the LOCKED design (docs/superpowers/plans/2026-08-multi-worker-jobs.md):
N workers reserve into N independent wallets with per-assignment references,
the job fills flexibly and completes per-worker, cancel refunds each worker's
own remaining reserve, and pre-existing single-worker jobs migrate cleanly.
"""
import importlib
from decimal import Decimal

from django.apps import apps as global_apps
from django.contrib.auth import get_user_model
from django.test import TestCase
from django.utils import timezone

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from jobs import services as job_services
from jobs.exceptions import JobError
from jobs.models import (
    Job,
    JobApplication,
    JobAssignment,
    JobDay,
    JobStatus,
)
from wallet import services as wallet_services
from wallet.models import LedgerEntry

User = get_user_model()
D = Decimal


class MultiWorkerBase(TestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="mwhirer", phone="+998911000001", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self._wc = 0

    def make_worker(self, daily_rate, top_up=D("100000")):
        self._wc += 1
        user = User.objects.create_user(
            username=f"mwworker{self._wc}",
            phone=f"+9989119{self._wc:05d}",
            role=Role.WORKER, password="x",
        )
        worker = WorkerProfile.objects.get(user=user)
        worker.daily_rate = D(str(daily_rate))
        worker.save()
        user.myid.mark_verified(pinfl=f"1234567890{self._wc:04d}")
        wallet_services.top_up(user.wallet, D(str(top_up)))
        return worker

    def post(self, *, days=1, workers_needed=1):
        job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=days,
        )
        if workers_needed != 1:
            job.workers_needed = workers_needed
            job.save(update_fields=["workers_needed"])
        return job

    def accept(self, job, worker):
        """Full apply -> offer -> accept handshake for one worker."""
        job_services.apply_to_job(job=job, worker_profile=worker)
        job_services.offer_to_worker(job=job, worker_profile=worker)
        return job_services.accept_offer(job=job, worker_profile=worker)


class SingleWorkerUnchangedTests(MultiWorkerBase):
    """workers_needed defaults to 1: the classic flow must be byte-for-byte the
    same money + completion behaviour, plus the Job.worker/commission mirror."""

    def test_default_headcount_is_one(self):
        job = self.post(days=2)
        self.assertEqual(job.workers_needed, 1)

    def test_single_worker_full_flow_and_mirror(self):
        worker = self.make_worker(150000)
        job = self.post(days=2)  # workers_needed defaults to 1
        job = self.accept(job, worker)

        wallet = worker.user.wallet
        wallet.refresh_from_db()
        self.assertEqual(wallet.reserved, D("45000.00"))  # 150000*2*15%
        self.assertEqual(job.status, JobStatus.ATTACHED)

        # Back-compat mirror: Job.worker + scalar locks populated from the
        # first (only) assignment so old serializers/views keep working.
        job.refresh_from_db()
        self.assertEqual(job.worker_id, worker.pk)
        self.assertEqual(job.commission_total, D("45000.00"))
        self.assertEqual(job.commission_per_day, D("22500.00"))
        self.assertEqual(job.daily_rate_locked, D("150000.00"))

        # One assignment, its own two days.
        self.assertEqual(job.assignments.count(), 1)
        assignment = job.assignments.get()
        self.assertEqual(assignment.days.count(), 2)
        self.assertEqual(job.work_days.count(), 2)

        for day in assignment.days.all():
            job_services.mark_proof_uploaded(job_day=day)
            job_services.confirm_day(job_day=day)

        job.refresh_from_db()
        wallet.refresh_from_db()
        assignment.refresh_from_db()
        worker.refresh_from_db()
        self.assertEqual(job.status, JobStatus.COMPLETED)
        self.assertEqual(assignment.status, JobAssignment.Status.COMPLETED)
        self.assertEqual(wallet.reserved, D("0.00"))
        self.assertEqual(worker.jobs_completed, 1)

    def test_single_worker_cancel_refunds_remaining(self):
        worker = self.make_worker(150000)
        job = self.post(days=2)
        job = self.accept(job, worker)
        day1 = job.assignments.get().days.get(day_index=1)
        job_services.mark_proof_uploaded(job_day=day1)
        job_services.confirm_day(job_day=day1)  # capture 22500

        job_services.cancel_job(job=job, reason="ended early")

        wallet = worker.user.wallet
        wallet.refresh_from_db()
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.CANCELLED)
        self.assertEqual(wallet.reserved, D("0.00"))
        # 100000 topped up - 22500 captured = 77500 available.
        self.assertEqual(wallet.available, D("77500.00"))
        self.assertEqual(
            job.assignments.get().status, JobAssignment.Status.CANCELLED)


class MultiWorkerMoneyTests(MultiWorkerBase):
    def test_two_workers_reserve_into_own_wallets_no_collision(self):
        a = self.make_worker(150000)   # per-day 22500
        b = self.make_worker(100000)   # per-day 15000
        job = self.post(days=2, workers_needed=2)

        job = self.accept(job, a)
        self.assertEqual(job.status, JobStatus.POSTED)  # not full yet
        job = self.accept(job, b)
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.ATTACHED)

        wa = a.user.wallet
        wb = b.user.wallet
        wa.refresh_from_db()
        wb.refresh_from_db()
        # Each wallet reserves ONLY its own worker's commission.
        self.assertEqual(wa.reserved, D("45000.00"))   # 22500*2
        self.assertEqual(wb.reserved, D("30000.00"))   # 15000*2

        asg_a = job.assignments.get(worker=a)
        asg_b = job.assignments.get(worker=b)
        # Distinct per-assignment reserve references -> no idempotency collision.
        ref_a = f"reserve-assignment-{asg_a.pk}"
        ref_b = f"reserve-assignment-{asg_b.pk}"
        self.assertNotEqual(ref_a, ref_b)
        self.assertTrue(LedgerEntry.objects.filter(reference=ref_a).exists())
        self.assertTrue(LedgerEntry.objects.filter(reference=ref_b).exists())
        self.assertEqual(asg_a.commission_total, D("45000.00"))
        self.assertEqual(asg_b.commission_total, D("30000.00"))

    def test_idempotent_reserve_per_assignment_does_not_double_charge(self):
        a = self.make_worker(150000)
        job = self.post(days=1, workers_needed=1)
        job = self.accept(job, a)
        asg = job.assignments.get()
        wallet = a.user.wallet
        wallet.refresh_from_db()
        before = wallet.reserved
        # Replaying the exact per-assignment reserve is a no-op.
        wallet_services.reserve_commission(
            wallet, asg.commission_total, job=job,
            reference=f"reserve-assignment-{asg.pk}",
        )
        wallet.refresh_from_db()
        self.assertEqual(wallet.reserved, before)


class FillLogicTests(MultiWorkerBase):
    def test_stays_posted_until_full_then_attaches(self):
        a = self.make_worker(120000)
        b = self.make_worker(120000)
        job = self.post(days=1, workers_needed=2)
        job = self.accept(job, a)
        self.assertEqual(job.status, JobStatus.POSTED)
        job = self.accept(job, b)
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.ATTACHED)

    def test_third_accept_on_full_job_rejected(self):
        a = self.make_worker(120000)
        b = self.make_worker(120000)
        c = self.make_worker(120000)
        job = self.post(days=1, workers_needed=2)
        # Offer to all three up front (over-offer allowed).
        for w in (a, b, c):
            job_services.apply_to_job(job=job, worker_profile=w)
            job_services.offer_to_worker(job=job, worker_profile=w)
        job_services.accept_offer(job=job, worker_profile=a)
        job_services.accept_offer(job=job, worker_profile=b)  # now full
        with self.assertRaises(JobError):
            job_services.accept_offer(job=job, worker_profile=c)

    def test_others_not_rejected_until_full(self):
        a = self.make_worker(120000)
        b = self.make_worker(120000)
        c = self.make_worker(120000)
        job = self.post(days=1, workers_needed=2)
        for w in (a, b, c):
            job_services.apply_to_job(job=job, worker_profile=w)
            job_services.offer_to_worker(job=job, worker_profile=w)

        job_services.accept_offer(job=job, worker_profile=a)
        # Job still POSTED, C's application must NOT be rejected yet.
        c_app = JobApplication.objects.get(job=job, worker=c)
        self.assertNotEqual(c_app.status, JobApplication.Status.REJECTED)

        job_services.accept_offer(job=job, worker_profile=b)  # fills the job
        c_app.refresh_from_db()
        self.assertEqual(c_app.status, JobApplication.Status.REJECTED)


class PerWorkerCompletionTests(MultiWorkerBase):
    def test_completion_is_independent_and_counts_once_each(self):
        a = self.make_worker(120000)
        b = self.make_worker(120000)
        job = self.post(days=2, workers_needed=2)
        job = self.accept(job, a)
        job = self.accept(job, b)
        job.refresh_from_db()

        asg_a = job.assignments.get(worker=a)
        asg_b = job.assignments.get(worker=b)

        # Worker A confirms both of THEIR days.
        for day in asg_a.days.all():
            job_services.mark_proof_uploaded(job_day=day)
            job_services.confirm_day(job_day=day)

        asg_a.refresh_from_db()
        asg_b.refresh_from_db()
        job.refresh_from_db()
        a.refresh_from_db()
        b.refresh_from_db()
        self.assertEqual(asg_a.status, JobAssignment.Status.COMPLETED)
        self.assertEqual(a.jobs_completed, 1)
        # B is unfinished -> the JOB is NOT completed.
        self.assertNotEqual(job.status, JobStatus.COMPLETED)
        self.assertNotEqual(asg_b.status, JobAssignment.Status.COMPLETED)
        self.assertEqual(b.jobs_completed, 0)

        # B finishes -> now the job completes; each counter bumped exactly once.
        for day in asg_b.days.all():
            job_services.mark_proof_uploaded(job_day=day)
            job_services.confirm_day(job_day=day)

        asg_b.refresh_from_db()
        job.refresh_from_db()
        a.refresh_from_db()
        b.refresh_from_db()
        self.assertEqual(asg_b.status, JobAssignment.Status.COMPLETED)
        self.assertEqual(job.status, JobStatus.COMPLETED)
        self.assertEqual(a.jobs_completed, 1)
        self.assertEqual(b.jobs_completed, 1)

    def test_underfilled_job_does_not_complete_and_slot_stays_fillable(self):
        # Regression (GJ1 review): a 2-worker job with only 1 attached (still
        # POSTED) must NOT complete when that lone worker finishes — else the
        # empty slot is locked forever (attach only accepts while POSTED).
        a = self.make_worker(120000)
        b = self.make_worker(120000)
        job = self.post(days=1, workers_needed=2)
        job = self.accept(job, a)
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.POSTED)  # 1 of 2 -> still open

        asg_a = job.assignments.get(worker=a)
        for day in asg_a.days.all():
            job_services.mark_proof_uploaded(job_day=day)
            job_services.confirm_day(job_day=day)

        asg_a.refresh_from_db()
        job.refresh_from_db()
        self.assertEqual(asg_a.status, JobAssignment.Status.COMPLETED)
        # The JOB stays POSTED — the empty slot is still fillable.
        self.assertEqual(job.status, JobStatus.POSTED)

        # Worker B can still be attached and finish -> only now the job completes.
        job = self.accept(job, b)
        asg_b = job.assignments.get(worker=b)
        for day in asg_b.days.all():
            job_services.mark_proof_uploaded(job_day=day)
            job_services.confirm_day(job_day=day)
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.COMPLETED)

    def test_days_are_isolated_between_assignments(self):
        a = self.make_worker(120000)
        b = self.make_worker(120000)
        job = self.post(days=2, workers_needed=2)
        job = self.accept(job, a)
        job = self.accept(job, b)
        job.refresh_from_db()

        asg_a = job.assignments.get(worker=a)
        asg_b = job.assignments.get(worker=b)
        self.assertEqual(asg_a.days.count(), 2)
        self.assertEqual(asg_b.days.count(), 2)
        self.assertEqual(job.work_days.count(), 4)  # both tracks under the job

        a_day1 = asg_a.days.get(day_index=1)
        job_services.mark_proof_uploaded(job_day=a_day1)
        job_services.confirm_day(job_day=a_day1)

        # B's days are untouched.
        for day in asg_b.days.all():
            self.assertEqual(day.status, JobDay.Status.PENDING)
            self.assertFalse(day.captured)


class CancelMultiWorkerTests(MultiWorkerBase):
    def test_cancel_releases_each_workers_remaining(self):
        a = self.make_worker(150000)   # per-day 22500
        b = self.make_worker(100000)   # per-day 15000
        job = self.post(days=2, workers_needed=2)
        job = self.accept(job, a)
        job = self.accept(job, b)
        job.refresh_from_db()

        asg_a = job.assignments.get(worker=a)
        # A works and confirms one day (captures 22500); B does nothing.
        a_day1 = asg_a.days.get(day_index=1)
        job_services.mark_proof_uploaded(job_day=a_day1)
        job_services.confirm_day(job_day=a_day1)

        job_services.cancel_job(job=job, reason="hirer ended early")

        wa = a.user.wallet
        wb = b.user.wallet
        wa.refresh_from_db()
        wb.refresh_from_db()
        # A: 45000 reserved - 22500 captured = 22500 released back.
        self.assertEqual(wa.reserved, D("0.00"))
        self.assertEqual(wa.available, D("77500.00"))  # 100000 - 22500 captured
        # B: full 30000 released back, nothing captured.
        self.assertEqual(wb.reserved, D("0.00"))
        self.assertEqual(wb.available, D("100000.00"))

        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.CANCELLED)
        for asg in job.assignments.all():
            self.assertEqual(asg.status, JobAssignment.Status.CANCELLED)


class FlexibleHeadcountTests(MultiWorkerBase):
    def test_can_edit_headcount_while_posted(self):
        job = self.post(days=1, workers_needed=1)
        job = job_services.set_workers_needed(job=job, workers_needed=3)
        self.assertEqual(job.workers_needed, 3)
        self.assertEqual(job.status, JobStatus.POSTED)

    def test_increasing_on_full_job_reopens_to_posted(self):
        a = self.make_worker(120000)
        job = self.post(days=1, workers_needed=1)
        job = self.accept(job, a)
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.ATTACHED)

        job = job_services.set_workers_needed(job=job, workers_needed=2)
        self.assertEqual(job.workers_needed, 2)
        self.assertEqual(job.status, JobStatus.POSTED)  # reopened

    def test_cannot_reduce_below_already_attached(self):
        a = self.make_worker(120000)
        b = self.make_worker(120000)
        job = self.post(days=1, workers_needed=2)
        job = self.accept(job, a)
        job = self.accept(job, b)
        with self.assertRaises(JobError):
            job_services.set_workers_needed(job=job, workers_needed=1)


class DataMigrationBackfillTests(TestCase):
    """The 0005 data migration turns each legacy single-worker Job (Job.worker
    set, JobDays with no assignment) into exactly one JobAssignment with the
    copied scalars and its JobDays reassigned. Idempotent."""

    def _backfill(self):
        mod = importlib.import_module(
            "jobs.migrations.0005_backfill_job_assignments")
        mod.backfill(global_apps, None)

    def test_legacy_job_gets_one_assignment_and_days_reassigned(self):
        category = Category.objects.create(name="Cleaning")
        hirer_user = User.objects.create_user(
            username="lghirer", phone="+998912000001", role=Role.HIRER,
            password="x")
        hirer = HirerProfile.objects.get(user=hirer_user)
        worker_user = User.objects.create_user(
            username="lgworker", phone="+998912000002", role=Role.WORKER,
            password="x")
        worker = WorkerProfile.objects.get(user=worker_user)

        now = timezone.now()
        # Build a legacy job by hand (bypassing the new services), with the
        # scalar locks + JobDays that carry NO assignment.
        job = Job.objects.create(
            hirer=hirer, category=category, title="Legacy", city="Tashkent",
            days=2, status=JobStatus.COMPLETED, worker=worker,
            daily_rate_locked=D("150000"), commission_rate_locked=D("0.15"),
            commission_per_day=D("22500"), commission_total=D("45000"),
            attached_at=now, completed_at=now,
        )
        for i in (1, 2):
            JobDay.objects.create(
                job=job, day_index=i, commission_amount=D("22500"),
                status=JobDay.Status.CONFIRMED, captured=True,
            )
        self.assertEqual(JobAssignment.objects.filter(job=job).count(), 0)

        self._backfill()

        asg = JobAssignment.objects.get(job=job, worker=worker)
        self.assertEqual(asg.daily_rate_locked, D("150000"))
        self.assertEqual(asg.commission_rate_locked, D("0.15"))
        self.assertEqual(asg.commission_per_day, D("22500"))
        self.assertEqual(asg.commission_total, D("45000"))
        self.assertEqual(asg.status, JobAssignment.Status.COMPLETED)
        self.assertEqual(asg.attached_at, now)
        self.assertEqual(asg.completed_at, now)
        # Both JobDays now belong to that assignment.
        self.assertEqual(asg.days.count(), 2)
        self.assertEqual(job.workers_needed, 1)

        # Idempotent: a second run neither duplicates nor errors.
        self._backfill()
        self.assertEqual(JobAssignment.objects.filter(job=job).count(), 1)
        self.assertEqual(asg.days.count(), 2)
