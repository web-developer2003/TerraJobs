"""API-level tests for the jobs endpoints: generic write verbs are disabled
and creation goes through the service layer (overhaul Task 20)."""
import shutil
import tempfile
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from jobs import services as job_services
from jobs.models import Job, JobPhoto, JobStatus

User = get_user_model()
D = Decimal

_PROOF_MEDIA = tempfile.mkdtemp(prefix="terrajobs-proofvis-test-media-")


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


class WorkerActionsGuardTests(APITestCase):
    """Test that worker actions (apply, accept_offer, decline_offer) guard
    against users whose role was changed to 'worker' after creation (who have
    no WorkerProfile row)."""

    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="apihirer", phone="+998900000040", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=1,
        )
        self.apply_url = reverse("job-apply", args=[self.job.pk])
        self.accept_offer_url = reverse("job-accept-offer", args=[self.job.pk])
        self.decline_offer_url = reverse("job-decline-offer", args=[self.job.pk])

    def test_apply_with_no_worker_profile_returns_403(self):
        """Create user with role='worker' but NO WorkerProfile (role-flipped
        after creation), then POST to apply -> expect 403, not 500."""
        # Create a user as HIRER initially, then flip role to WORKER.
        # Signal only creates profile on creation with original role, so
        # flipping after creation leaves no WorkerProfile.
        user = User.objects.create_user(
            username="roleflipped", phone="+998900000099", role=Role.HIRER,
            password="x",
        )
        # Verify no WorkerProfile exists
        self.assertFalse(WorkerProfile.objects.filter(user=user).exists())
        # Flip role to WORKER
        user.role = Role.WORKER
        user.save()
        # Authenticate and try to apply
        self.client.force_authenticate(user)
        resp = self.client.post(self.apply_url, {"message": "Test"}, format="json")
        self.assertEqual(resp.status_code, 403)
        self.assertIn("Worker profile not found.", resp.json().get("detail", ""))

    def test_accept_offer_with_no_worker_profile_returns_403(self):
        """accept_offer should return 403 if WorkerProfile is missing."""
        user = User.objects.create_user(
            username="roleflipped2", phone="+998900000098", role=Role.HIRER,
            password="x",
        )
        user.role = Role.WORKER
        user.save()
        # Authenticate and try to accept offer
        self.client.force_authenticate(user)
        resp = self.client.post(
            self.accept_offer_url,
            {"scheduled_start_date": "2026-07-04"},
            format="json"
        )
        self.assertEqual(resp.status_code, 403)
        self.assertIn("Worker profile not found.", resp.json().get("detail", ""))

    def test_decline_offer_with_no_worker_profile_returns_403(self):
        """decline_offer should return 403 if WorkerProfile is missing."""
        user = User.objects.create_user(
            username="roleflipped3", phone="+998900000097", role=Role.HIRER,
            password="x",
        )
        user.role = Role.WORKER
        user.save()
        # Authenticate and try to decline offer
        self.client.force_authenticate(user)
        resp = self.client.post(self.decline_offer_url, format="json")
        self.assertEqual(resp.status_code, 403)
        self.assertIn("Worker profile not found.", resp.json().get("detail", ""))



@override_settings(MEDIA_ROOT=_PROOF_MEDIA)
class ProofPhotoVisibilityTests(APITestCase):
    """Block-review finding: proof photos (and their geotags) are private to
    the job's two parties — a non-party who can view the job must NOT see them."""

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(_PROOF_MEDIA, ignore_errors=True)

    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="pvhirer", phone="+998900000140", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="pvworker", phone="+998900000141", role=Role.WORKER,
            password="x")
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.worker.daily_rate = D("150000")
        self.worker.save()
        self.worker_user.myid.mark_verified(pinfl="12345678901299")
        from wallet import services as wallet_services
        wallet_services.top_up(self.worker_user.wallet, D("60000"))
        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=1)
        job_services.apply_to_job(job=self.job, worker_profile=self.worker)
        self.job = job_services.attach_worker(
            job=self.job, worker_profile=self.worker)
        day = self.job.work_days.get(day_index=1)
        JobPhoto.objects.create(
            job_day=day,
            image=SimpleUploadedFile("p.jpg", b"x", content_type="image/jpeg"),
            uploaded_by=self.worker_user)
        self.detail_url = reverse("job-detail", args=[self.job.pk])
        self.stranger = User.objects.create_user(
            username="pvstranger", phone="+998900000142", role=Role.WORKER,
            password="x")

    def _photos_in(self, resp):
        days = resp.json().get("work_days", [])
        return [p for d in days for p in d.get("photos", [])]

    def test_hirer_sees_proof_photos(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(self.detail_url)
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(len(self._photos_in(resp)), 1)

    def test_attached_worker_sees_proof_photos(self):
        self.client.force_authenticate(self.worker_user)
        resp = self.client.get(self.detail_url)
        self.assertEqual(len(self._photos_in(resp)), 1)

    def test_non_party_cannot_see_proof_photos(self):
        self.client.force_authenticate(self.stranger)
        resp = self.client.get(self.detail_url)
        self.assertEqual(resp.status_code, 200)  # the job itself is viewable...
        self.assertEqual(self._photos_in(resp), [])  # ...but not the proof


@override_settings(MEDIA_ROOT=_PROOF_MEDIA)
class ProofPhotoSanitizationTests(APITestCase):
    """Block-review finding: the serializer stripped the lat/long COLUMNS, but
    the stored JPEG still carried its original GPS EXIF — so surfacing proof
    photos on a worker's public profile leaked exactly the location we claim to
    hide. Uploads are now re-encoded (all metadata dropped) and stored under a
    server-derived filename (a valid image named `evil.html` must never be
    served as text/html from the API origin)."""

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(_PROOF_MEDIA, ignore_errors=True)

    def setUp(self):
        category = Category.objects.create(name="Cleaning")
        hirer_user = User.objects.create_user(
            username="sanhirer", phone="+998900000160", role=Role.HIRER,
            password="x")
        hirer = HirerProfile.objects.get(user=hirer_user)
        self.worker_user = User.objects.create_user(
            username="sanworker", phone="+998900000161", role=Role.WORKER,
            password="x")
        worker = WorkerProfile.objects.get(user=self.worker_user)
        worker.daily_rate = Decimal("150000")
        worker.save()
        self.worker_user.myid.mark_verified(pinfl="12345678901266")
        from wallet import services as wallet_services
        wallet_services.top_up(self.worker_user.wallet, Decimal("60000"))
        job = job_services.post_job(
            hirer=hirer, category=category, title="Clean flat",
            city="Tashkent", days=1)
        job_services.apply_to_job(job=job, worker_profile=worker)
        job = job_services.attach_worker(job=job, worker_profile=worker)
        self.day = job.work_days.get(day_index=1)
        self.url = reverse("job-day-upload-proof", args=[self.day.pk])
        self.client.force_authenticate(self.worker_user)

    def _geotagged_jpeg(self):
        """A real JPEG carrying EXIF we can look for after the round trip."""
        import io as _io
        from PIL import Image
        exif = Image.Exif()
        exif[0x0110] = "SPY-CAM-9000"          # Model
        exif[0x8825] = {1: "N", 2: (41.0, 18.0, 0.0)}  # GPSInfo
        buf = _io.BytesIO()
        Image.new("RGB", (8, 8), (10, 20, 30)).save(
            buf, format="JPEG", exif=exif.tobytes())
        return buf.getvalue()

    def test_exif_is_stripped_from_stored_proof_photos(self):
        upload = SimpleUploadedFile(
            "geo.jpg", self._geotagged_jpeg(), content_type="image/jpeg")
        resp = self.client.post(self.url, {"images": upload}, format="multipart")
        self.assertEqual(resp.status_code, 200, resp.data)

        from PIL import Image
        photo = JobPhoto.objects.get(job_day=self.day)
        with Image.open(photo.image.path) as stored:
            exif = stored.getexif()
        self.assertNotIn(0x0110, exif, "camera model survived re-encoding")
        self.assertNotIn(0x8825, exif, "GPS EXIF survived re-encoding")

    def test_stored_filename_comes_from_the_detected_format(self):
        upload = SimpleUploadedFile(
            "evil.html", self._geotagged_jpeg(), content_type="text/html")
        resp = self.client.post(self.url, {"images": upload}, format="multipart")
        self.assertEqual(resp.status_code, 200, resp.data)

        photo = JobPhoto.objects.get(job_day=self.day)
        self.assertTrue(photo.image.name.endswith(".jpg"), photo.image.name)
        self.assertNotIn("evil", photo.image.name)
        self.assertNotIn(".html", photo.image.name)

    def test_non_image_proof_is_rejected(self):
        bad = SimpleUploadedFile(
            "notreally.jpg", b"<html>nope</html>", content_type="image/jpeg")
        resp = self.client.post(self.url, {"images": bad}, format="multipart")
        self.assertEqual(resp.status_code, 400)
        self.assertFalse(JobPhoto.objects.filter(job_day=self.day).exists())
        self.day.refresh_from_db()
        self.assertIsNone(self.day.proof_uploaded_at)
