"""GJ3: every worker with a live JobAssignment is a party to the job, so all
of them (not just the legacy ``Job.worker`` mirror of the FIRST assignment) can
open and see disputes on it."""
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from disputes.models import Dispute
from jobs import services as job_services
from jobs.models import JobStatus
from wallet import services as wallet_services

User = get_user_model()
D = Decimal


def _rows(response):
    data = response.data
    return data["results"] if isinstance(data, dict) else data


class MultiWorkerDisputePartyTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="d-h", phone="+998900000300", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)

        def _worker(username, phone):
            user = User.objects.create_user(
                username=username, phone=phone, role=Role.WORKER, password="x")
            profile = WorkerProfile.objects.get(user=user)
            profile.daily_rate = D("100000")
            profile.save(update_fields=["daily_rate"])
            wallet_services.top_up(user.wallet, D("100000"))
            return user, profile

        self.a_user, self.worker_a = _worker("d-a", "+998900000301")
        self.b_user, self.worker_b = _worker("d-b", "+998900000302")
        self.c_user, self.worker_c = _worker("d-c", "+998900000303")

        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Move a piano",
            city="Tashkent", days=1, workers_needed=2)
        for profile in (self.worker_a, self.worker_b):
            self.job = job_services.attach_worker(
                job=self.job, worker_profile=profile)
        # Job.worker mirrors the FIRST assignment only.
        self.assertEqual(self.job.worker_id, self.worker_a.id)

    def _open_dispute(self, user, reason="Not paid"):
        self.client.force_authenticate(user)
        return self.client.post(
            reverse("disputes"), {"job": self.job.id, "reason": reason})

    def test_second_attached_worker_can_open_a_dispute(self):
        resp = self._open_dispute(self.b_user)
        self.assertEqual(resp.status_code, 201)
        self.assertEqual(Dispute.objects.get().opened_by, self.b_user)
        self.job.refresh_from_db()
        self.assertEqual(self.job.status, JobStatus.DISPUTED)

    def test_second_attached_worker_sees_disputes_on_their_job(self):
        self._open_dispute(self.hirer_user)
        self.client.force_authenticate(self.b_user)
        resp = self.client.get(reverse("disputes"))
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(len(_rows(resp)), 1)

    def test_first_worker_and_hirer_still_see_it(self):
        self._open_dispute(self.b_user)
        for user in (self.a_user, self.hirer_user):
            with self.subTest(user=user.username):
                self.client.force_authenticate(user)
                resp = self.client.get(reverse("disputes"))
                self.assertEqual(len(_rows(resp)), 1)

    def test_dispute_is_listed_once_not_duplicated_per_assignment(self):
        # The assignments join multiplies rows without a distinct().
        self._open_dispute(self.hirer_user)
        self.client.force_authenticate(self.hirer_user)
        self.assertEqual(len(_rows(self.client.get(reverse("disputes")))), 1)

    def test_non_party_cannot_open_or_see_disputes(self):
        self._open_dispute(self.hirer_user)
        self.client.force_authenticate(self.c_user)
        self.assertEqual(len(_rows(self.client.get(reverse("disputes")))), 0)
        resp = self._open_dispute(self.c_user)
        self.assertEqual(resp.status_code, 400)


class SingleWorkerDisputeTests(APITestCase):
    """Pins the legacy one-worker behaviour."""

    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="d1-h", phone="+998900000310", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="d1-w", phone="+998900000311", role=Role.WORKER,
            password="x")
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.worker.daily_rate = D("100000")
        self.worker.save(update_fields=["daily_rate"])
        wallet_services.top_up(self.worker_user.wallet, D("100000"))
        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean",
            city="Tashkent", days=1)

    def test_legacy_job_worker_without_assignment_is_still_a_party(self):
        # A row from before JobAssignment existed: only the mirror is set.
        self.job.worker = self.worker
        self.job.save(update_fields=["worker"])
        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(
            reverse("disputes"), {"job": self.job.id, "reason": "No pay"})
        self.assertEqual(resp.status_code, 201)
        self.assertEqual(len(_rows(self.client.get(reverse("disputes")))), 1)
