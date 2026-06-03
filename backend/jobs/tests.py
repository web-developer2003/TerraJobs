"""Integration tests for the full job + wallet flow against the real ORM.

Run on a machine with the dependencies installed:

    cd backend
    pip install -r requirements.txt
    python manage.py test jobs -v 2
"""
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.test import TestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from jobs import services as job_services
from jobs.exceptions import JobError
from jobs.models import JobStatus
from wallet import services as wallet_services

User = get_user_model()
D = Decimal


class JobFlowTests(TestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")

        # Hirer (signal creates HirerProfile).
        self.hirer_user = User.objects.create_user(
            username="hirer1", phone="+998900000001", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)

        # Worker (signal creates WorkerProfile + Wallet + MyIDVerification).
        self.worker_user = User.objects.create_user(
            username="worker1", phone="+998900000002", role=Role.WORKER,
            password="x",
        )
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.worker.daily_rate = D("150000")
        self.worker.save()
        # Verify myID and fund the wallet.
        self.worker_user.myid.mark_verified(pinfl="12345678901234")
        wallet_services.top_up(self.worker_user.wallet, D("60000"))

    def _post(self, days=2):
        return job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=days,
        )

    def test_happy_path_two_day_job(self):
        job = self._post(days=2)
        job_services.apply_to_job(job=job, worker_profile=self.worker)
        job = job_services.attach_worker(job=job, worker_profile=self.worker)

        wallet = self.worker_user.wallet
        wallet.refresh_from_db()
        # 150000 * 2 * 15% = 45000 reserved; 60000 - 45000 = 15000 available.
        self.assertEqual(wallet.reserved, D("45000.00"))
        self.assertEqual(wallet.available, D("15000.00"))
        self.assertEqual(job.status, JobStatus.ATTACHED)
        self.assertEqual(job.work_days.count(), 2)

        # Confirm both days.
        for day in job.work_days.all():
            job_services.mark_proof_uploaded(job_day=day)
            job_services.confirm_day(job_day=day)

        job.refresh_from_db()
        wallet.refresh_from_db()
        self.assertEqual(job.status, JobStatus.COMPLETED)
        self.assertEqual(wallet.reserved, D("0.00"))
        self.assertEqual(wallet.available, D("15000.00"))  # unused stays
        self.worker.refresh_from_db()
        self.assertEqual(self.worker.jobs_completed, 1)

    def test_cancel_after_one_day_releases_remaining(self):
        job = self._post(days=2)
        job = job_services.attach_worker(job=job, worker_profile=self.worker)
        day1 = job.work_days.get(day_index=1)
        job_services.mark_proof_uploaded(job_day=day1)
        job_services.confirm_day(job_day=day1)  # capture 22500

        job_services.cancel_job(job=job, reason="hirer ended early")

        wallet = self.worker_user.wallet
        wallet.refresh_from_db()
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.CANCELLED)
        self.assertEqual(wallet.reserved, D("0.00"))
        # 60000 - 22500 captured = 37500 left, all available.
        self.assertEqual(wallet.available, D("37500.00"))

    def test_insufficient_balance_blocks_attach(self):
        # Drain the wallet below the minimum.
        wallet_services.refund(self.worker_user.wallet, D("60000"))
        job = self._post(days=1)
        with self.assertRaises(JobError):
            job_services.attach_worker(job=job, worker_profile=self.worker)

    def test_auto_confirm_after_deadline(self):
        from django.utils import timezone
        from datetime import timedelta

        job = self._post(days=1)
        job = job_services.attach_worker(job=job, worker_profile=self.worker)
        day = job.work_days.get(day_index=1)
        job_services.mark_proof_uploaded(job_day=day)
        # Force the deadline into the past.
        day.auto_confirm_deadline = timezone.now() - timedelta(hours=1)
        day.save()

        confirmed = job_services.run_auto_confirmations()
        self.assertEqual(confirmed, 1)
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.COMPLETED)

    def test_idempotent_reserve_does_not_double_charge(self):
        job = self._post(days=1)
        wallet = self.worker_user.wallet
        # Manually call reserve twice with the same reference.
        wallet_services.reserve_commission(
            wallet, D("22500"), job=job, reference=f"reserve-job-{job.pk}"
        )
        wallet_services.reserve_commission(
            wallet, D("22500"), job=job, reference=f"reserve-job-{job.pk}"
        )
        wallet.refresh_from_db()
        self.assertEqual(wallet.reserved, D("22500.00"))  # only once
