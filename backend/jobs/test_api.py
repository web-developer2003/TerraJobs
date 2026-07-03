"""API-level tests for the jobs endpoints: generic write verbs are disabled
and creation goes through the service layer (overhaul Task 20)."""
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role
from jobs import services as job_services
from jobs.models import Job, JobStatus

User = get_user_model()
D = Decimal


class JobViewSetLockdownTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="apihirer", phone="+998900000040", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="apiworker", phone="+998900000041", role=Role.WORKER,
            password="x",
        )
        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=1,
        )
        self.detail_url = reverse("job-detail", args=[self.job.pk])
        self.list_url = reverse("job-list")

    def test_patch_returns_405_even_for_owner(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.patch(
            self.detail_url, {"title": "hacked"}, format="json")
        self.assertEqual(resp.status_code, 405)
        self.job.refresh_from_db()
        self.assertEqual(self.job.title, "Clean flat")

    def test_put_returns_405_even_for_owner(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.put(
            self.detail_url, {"title": "hacked", "days": 9}, format="json")
        self.assertEqual(resp.status_code, 405)

    def test_delete_returns_405_even_for_owner(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.delete(self.detail_url)
        self.assertEqual(resp.status_code, 405)
        self.assertTrue(Job.objects.filter(pk=self.job.pk).exists())

    def test_patch_returns_405_for_non_owner_too(self):
        self.client.force_authenticate(self.worker_user)
        resp = self.client.patch(
            self.detail_url, {"title": "hacked"}, format="json")
        self.assertEqual(resp.status_code, 405)

    def test_post_creates_job_via_service_and_increments_counter(self):
        self.client.force_authenticate(self.hirer_user)
        before = HirerProfile.objects.get(pk=self.hirer.pk).jobs_posted
        resp = self.client.post(self.list_url, {
            "title": "Move boxes",
            "category_id": self.category.pk,
            "city": "Tashkent",
            "days": 2,
        }, format="json")
        self.assertEqual(resp.status_code, 201)
        job = Job.objects.get(pk=resp.json()["id"])
        self.assertEqual(job.status, JobStatus.POSTED)
        self.assertEqual(job.hirer, self.hirer)
        self.assertEqual(job.days, 2)
        self.hirer.refresh_from_db()
        self.assertEqual(self.hirer.jobs_posted, before + 1)

    def test_worker_cannot_post(self):
        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(self.list_url, {
            "title": "Nope", "category_id": self.category.pk, "days": 1,
        }, format="json")
        self.assertEqual(resp.status_code, 403)

    def test_perform_create_defensive_guard_rejects_non_hirer(self):
        """Test that perform_create guard rejects worker posts with PermissionDenied.

        Defense-in-depth: even if the create() gate is refactored away,
        perform_create's own guard ensures a missing HirerProfile raises
        PermissionDenied (403) rather than DoesNotExist (500).
        """
        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(self.list_url, {
            "title": "Nope", "category_id": self.category.pk, "days": 1,
        }, format="json")
        self.assertEqual(resp.status_code, 403)
        self.assertIn("Only hirers can post jobs.", resp.json().get("detail", ""))

