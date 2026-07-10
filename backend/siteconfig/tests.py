"""Tests for the AppSettings singleton, GET /api/config/, and the
proof-required enforcement on the photo-less day-done path."""
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.test import TestCase
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from jobs import services as job_services

from .models import AppSettings

User = get_user_model()
D = Decimal


class AppSettingsSingletonTests(TestCase):
    def test_defaults_are_true(self):
        settings_row = AppSettings.load()
        self.assertTrue(settings_row.proof_required)
        self.assertTrue(settings_row.rating_required)

    def test_load_creates_only_one_row(self):
        AppSettings.load()
        AppSettings.load()
        self.assertEqual(AppSettings.objects.count(), 1)

    def test_save_always_pins_pk_to_one(self):
        settings_row = AppSettings.load()
        settings_row.proof_required = False
        settings_row.save()

        other = AppSettings(proof_required=False, rating_required=False)
        other.pk = None
        other.save()

        self.assertEqual(AppSettings.objects.count(), 1)
        self.assertEqual(AppSettings.objects.get().pk, 1)

    def test_load_returns_same_row_after_update(self):
        settings_row = AppSettings.load()
        settings_row.rating_required = False
        settings_row.save()

        reloaded = AppSettings.load()
        self.assertEqual(reloaded.pk, 1)
        self.assertFalse(reloaded.rating_required)


class AppConfigEndpointTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="configuser", phone="+998900000060", role=Role.WORKER,
            password="x",
        )
        self.url = reverse("app-config")

    def test_requires_authentication(self):
        resp = self.client.get(self.url)
        self.assertIn(resp.status_code, (401, 403))

    def test_returns_defaults_when_authenticated(self):
        self.client.force_authenticate(self.user)
        resp = self.client.get(self.url)
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(resp.json(), {
            "proof_required": True,
            "rating_required": True,
        })

    def test_reflects_updated_settings_row(self):
        settings_row = AppSettings.load()
        settings_row.proof_required = False
        settings_row.rating_required = False
        settings_row.save()

        self.client.force_authenticate(self.user)
        resp = self.client.get(self.url)
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(resp.json(), {
            "proof_required": False,
            "rating_required": False,
        })


class ProofRequiredEnforcementTests(APITestCase):
    """Enforcement lives in jobs.views.MarkDayDoneView, gated by
    AppSettings.proof_required. Exercised here (rather than jobs/) because
    it's this task's contract, not a jobs-app behavior change."""

    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="cfghirer", phone="+998900000061", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="cfgworker", phone="+998900000062", role=Role.WORKER,
            password="x",
        )
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.worker.daily_rate = D("150000")
        self.worker.save()
        self.worker_user.myid.mark_verified(pinfl="12345678901234")

        from wallet import services as wallet_services
        wallet_services.top_up(self.worker_user.wallet, D("60000"))

        job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=1,
        )
        job_services.apply_to_job(job=job, worker_profile=self.worker)
        job = job_services.attach_worker(job=job, worker_profile=self.worker)
        self.day = job.work_days.get(day_index=1)
        self.mark_done_url = reverse("job-day-mark-done", args=[self.day.pk])

    def test_photo_less_mark_done_rejected_when_proof_required(self):
        settings_row = AppSettings.load()
        self.assertTrue(settings_row.proof_required)  # default

        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(self.mark_done_url, format="json")

        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.json(), {"detail": "Proof photo required."})
        self.day.refresh_from_db()
        self.assertIsNone(self.day.proof_uploaded_at)

    def test_photo_less_mark_done_succeeds_when_proof_not_required(self):
        settings_row = AppSettings.load()
        settings_row.proof_required = False
        settings_row.save()

        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(self.mark_done_url, format="json")

        self.assertEqual(resp.status_code, 200)
        self.day.refresh_from_db()
        self.assertIsNotNone(self.day.proof_uploaded_at)

    def test_photo_less_upload_proof_rejected_when_proof_required(self):
        # upload-proof with NO image file is a SECOND photo-less completion
        # path — it must be gated exactly like mark-done (block-review finding).
        url = reverse("job-day-upload-proof", args=[self.day.pk])
        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(url, format="multipart")
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.json(), {"detail": "Proof photo required."})
        self.day.refresh_from_db()
        self.assertIsNone(self.day.proof_uploaded_at)
