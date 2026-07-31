"""API tests for the profile avatar upload/clear endpoint (Phase F, F2) and
its exposure on UserSerializer / WorkerDetailSerializer."""
import io
import os
import shutil
import tempfile

from django.contrib.auth import get_user_model
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.urls import reverse
from PIL import Image
from rest_framework.test import APITestCase

from accounts.models import Role, WorkerProfile

User = get_user_model()

MEDIA_ROOT = tempfile.mkdtemp(prefix="terrajobs-accounts-test-media-")


def png_bytes():
    """A real (Pillow-generated) 1x1 PNG so ImageField's content validation
    passes -- hand-rolled PNG bytes are too easy to get subtly wrong."""
    buf = io.BytesIO()
    Image.new("RGB", (1, 1), color=(255, 0, 0)).save(buf, format="PNG")
    return buf.getvalue()


def png_upload(name="avatar.png"):
    return SimpleUploadedFile(name, png_bytes(), content_type="image/png")


def raster_bytes(fmt, size=(1, 1), noise=False):
    """A real Pillow-encoded raster in `fmt` ("GIF", "BMP", "PNG", ...).

    `noise` fills the image with random pixels, which PNG cannot compress --
    the only honest way to build a genuinely oversized *valid* image.
    """
    if noise:
        img = Image.frombytes(
            "RGB", size, os.urandom(size[0] * size[1] * 3),
        )
    else:
        img = Image.new("RGB", size, color=(0, 128, 255))
    buf = io.BytesIO()
    img.save(buf, format=fmt)
    return buf.getvalue()


@override_settings(MEDIA_ROOT=MEDIA_ROOT)
class AvatarUploadTests(APITestCase):
    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA_ROOT, ignore_errors=True)

    def setUp(self):
        self.user = User.objects.create_user(
            username="avatarworker", phone="+998900000090",
            role=Role.WORKER, password="x",
        )
        self.worker_profile = WorkerProfile.objects.get(user=self.user)
        self.avatar_url = reverse("my-avatar")

    def test_post_uploads_avatar_and_returns_absolute_url(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(
            self.avatar_url, {"image": png_upload()}, format="multipart",
        )
        self.assertEqual(resp.status_code, 200, resp.data)
        avatar = resp.data["avatar"]
        self.assertIsNotNone(avatar)
        self.assertTrue(avatar.startswith("http://"))
        self.assertIn("/media/avatars/", avatar)

        self.user.refresh_from_db()
        self.assertTrue(bool(self.user.avatar))

    def test_delete_clears_avatar(self):
        self.client.force_authenticate(self.user)
        self.client.post(
            self.avatar_url, {"image": png_upload()}, format="multipart",
        )
        self.user.refresh_from_db()
        self.assertTrue(bool(self.user.avatar))

        resp = self.client.delete(self.avatar_url)
        self.assertEqual(resp.status_code, 200, resp.data)
        self.assertIsNone(resp.data["avatar"])

        self.user.refresh_from_db()
        self.assertFalse(bool(self.user.avatar))

    def test_post_missing_image_is_400(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(self.avatar_url, {}, format="multipart")
        self.assertEqual(resp.status_code, 400)

    def test_post_blank_image_field_is_400(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(
            self.avatar_url, {"image": ""}, format="multipart",
        )
        self.assertEqual(resp.status_code, 400)

    def test_unauthenticated_post_is_rejected(self):
        resp = self.client.post(
            self.avatar_url, {"image": png_upload()}, format="multipart",
        )
        self.assertIn(resp.status_code, (401, 403))

    def test_unauthenticated_delete_is_rejected(self):
        resp = self.client.delete(self.avatar_url)
        self.assertIn(resp.status_code, (401, 403))

    def test_me_endpoint_includes_avatar_key(self):
        self.client.force_authenticate(self.user)
        resp = self.client.get(reverse("me"))
        self.assertEqual(resp.status_code, 200)
        self.assertIn("avatar", resp.data)
        self.assertIsNone(resp.data["avatar"])

        self.client.post(
            self.avatar_url, {"image": png_upload()}, format="multipart",
        )
        resp = self.client.get(reverse("me"))
        self.assertIsNotNone(resp.data["avatar"])
        self.assertTrue(resp.data["avatar"].startswith("http://"))

    def test_worker_detail_endpoint_includes_avatar_key(self):
        hirer = User.objects.create_user(
            username="avatarhirer", phone="+998900000091",
            role=Role.HIRER, password="x",
        )
        self.client.force_authenticate(hirer)
        resp = self.client.get(
            reverse("worker-detail", args=[self.worker_profile.pk])
        )
        self.assertEqual(resp.status_code, 200)
        self.assertIn("avatar", resp.data)
        self.assertIsNone(resp.data["avatar"])

        self.client.force_authenticate(self.user)
        self.client.post(
            self.avatar_url, {"image": png_upload()}, format="multipart",
        )

        self.client.force_authenticate(hirer)
        resp = self.client.get(
            reverse("worker-detail", args=[self.worker_profile.pk])
        )
        self.assertIsNotNone(resp.data["avatar"])
        self.assertTrue(resp.data["avatar"].startswith("http://"))


@override_settings(MEDIA_ROOT=MEDIA_ROOT)
class AvatarValidationTests(APITestCase):
    """Block-review finding: the upload must reject non-images and oversized
    files so nothing non-raster is stored under the public media path."""

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA_ROOT, ignore_errors=True)

    def setUp(self):
        self.user = User.objects.create_user(
            username="avval", phone="+998900000131",
            role=Role.WORKER, password="x",
        )
        self.url = reverse("my-avatar")
        self.client.force_authenticate(self.user)

    def test_non_image_content_type_rejected(self):
        f = SimpleUploadedFile(
            "x.html", b"<html>hi</html>", content_type="text/html")
        resp = self.client.post(self.url, {"image": f}, format="multipart")
        self.assertEqual(resp.status_code, 400)
        self.user.refresh_from_db()
        self.assertFalse(self.user.avatar)

    def test_spoofed_image_content_type_rejected(self):
        # image/png content-type but the bytes are not a real image.
        f = SimpleUploadedFile(
            "x.png", b"definitely not a real png", content_type="image/png")
        resp = self.client.post(self.url, {"image": f}, format="multipart")
        self.assertEqual(resp.status_code, 400)
        self.user.refresh_from_db()
        self.assertFalse(self.user.avatar)

    def test_oversized_image_rejected(self):
        """A genuinely oversized *valid* PNG must be refused by the size cap.

        Pinning note: this deliberately uploads real, decodable image bytes.
        Zero-filled padding would be rejected by Pillow no matter what, so the
        test would still pass with MAX_AVATAR_BYTES deleted. The asserted
        detail string is the size branch specifically.
        """
        payload = raster_bytes("PNG", size=(1500, 1500), noise=True)
        self.assertGreater(len(payload), 5 * 1024 * 1024)
        # Sanity: the bytes really are a loadable image, so the only thing
        # that can reject them is the size check.
        Image.open(io.BytesIO(payload)).verify()

        big = SimpleUploadedFile("big.png", payload, content_type="image/png")
        resp = self.client.post(self.url, {"image": big}, format="multipart")
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.data["detail"], "Image too large (max 5 MB).")
        self.user.refresh_from_db()
        self.assertFalse(self.user.avatar)

    def test_valid_but_disallowed_format_rejected(self):
        """ALLOWED_AVATAR_FORMATS must actually gate: GIF/BMP decode fine but
        are not in the allowlist, so they get a 400 and are never stored."""
        for fmt, name in (("GIF", "x.gif"), ("BMP", "x.bmp")):
            with self.subTest(fmt=fmt):
                f = SimpleUploadedFile(
                    name, raster_bytes(fmt), content_type="image/*")
                resp = self.client.post(
                    self.url, {"image": f}, format="multipart")
                self.assertEqual(resp.status_code, 400, resp.data)
                self.assertIn("Unsupported image type", resp.data["detail"])
                self.user.refresh_from_db()
                self.assertFalse(self.user.avatar)

    def test_stored_filename_extension_comes_from_detected_format(self):
        """Block-review finding: a PNG uploaded as `evil.html` must NOT be
        stored under a .html name -- media is served from the API origin, so
        a polyglot returned as text/html would be stored XSS.

        The stored name is derived from the Pillow-detected format only; the
        client-supplied name is discarded entirely.
        """
        f = SimpleUploadedFile("evil.html", png_bytes(), content_type="text/html")
        resp = self.client.post(self.url, {"image": f}, format="multipart")
        self.assertEqual(resp.status_code, 200, resp.data)

        self.user.refresh_from_db()
        name = self.user.avatar.name
        self.assertTrue(name.endswith(".png"), name)
        self.assertNotIn(".html", name)
        self.assertNotIn("evil", name)
        # ...and the URL handed to clients carries the safe name too.
        self.assertTrue(resp.data["avatar"].endswith(".png"), resp.data["avatar"])

    def test_stored_filename_is_unique_per_upload(self):
        """Two uploads must not collide on one path (the uuid does that)."""
        self.client.post(
            self.url, {"image": png_upload()}, format="multipart")
        self.user.refresh_from_db()
        first = self.user.avatar.name

        self.client.post(
            self.url, {"image": png_upload()}, format="multipart")
        self.user.refresh_from_db()
        self.assertNotEqual(first, self.user.avatar.name)

    def test_webp_upload_is_stored_as_webp(self):
        f = SimpleUploadedFile(
            "photo.jpeg", raster_bytes("WEBP"), content_type="image/jpeg")
        resp = self.client.post(self.url, {"image": f}, format="multipart")
        self.assertEqual(resp.status_code, 200, resp.data)
        self.user.refresh_from_db()
        # Extension follows the real format, not the lying filename.
        self.assertTrue(self.user.avatar.name.endswith(".webp"),
                        self.user.avatar.name)

    def test_valid_png_still_accepted(self):
        resp = self.client.post(
            self.url, {"image": png_upload()}, format="multipart")
        self.assertEqual(resp.status_code, 200)
        self.user.refresh_from_db()
        self.assertTrue(self.user.avatar)

    def test_real_image_sent_as_octet_stream_is_accepted(self):
        """Regression: mobile pickers upload with no/opaque content type.

        image_picker reports a null mimeType, so the multipart part arrives as
        application/octet-stream. Validation must key off the DECODED bytes
        (Pillow), not the client-declared type — otherwise every real
        camera/gallery avatar upload is rejected.
        """
        f = SimpleUploadedFile(
            "avatar", png_bytes(), content_type="application/octet-stream")
        resp = self.client.post(self.url, {"image": f}, format="multipart")
        self.assertEqual(resp.status_code, 200, resp.data)
        self.user.refresh_from_db()
        self.assertTrue(self.user.avatar)


class ChangePasswordTests(APITestCase):
    """Phase F, GB3: in-session change-password endpoint.

    POST /api/me/change-password/ {current_password, new_password}. Verifies
    the current password, validates the new one, and updates the hash. The
    caller's existing ACCESS token keeps working; outstanding REFRESH tokens
    are revoked and a fresh pair is returned (see
    PasswordChangeRevokesRefreshTokensTests).
    """

    OLD_PASSWORD = "old-pass-12345"
    NEW_PASSWORD = "new-pass-67890"

    def setUp(self):
        self.user = User.objects.create_user(
            username="pwuser", phone="+998900000200",
            role=Role.WORKER, password=self.OLD_PASSWORD,
        )
        self.url = reverse("change-password")

    def test_url_resolves_under_api_me(self):
        self.assertEqual(self.url, "/api/me/change-password/")

    def _login(self, password):
        return self.client.post(
            reverse("login"),
            {"phone": self.user.phone, "password": password},
        )

    def test_valid_change_updates_password(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(
            self.url,
            {"current_password": self.OLD_PASSWORD,
             "new_password": self.NEW_PASSWORD},
        )
        self.assertEqual(resp.status_code, 200, resp.data)
        self.assertEqual(resp.data["detail"], "Password changed.")

        self.user.refresh_from_db()
        self.assertTrue(self.user.check_password(self.NEW_PASSWORD))
        self.assertFalse(self.user.check_password(self.OLD_PASSWORD))

        # The user can authenticate with the NEW password, not the old one.
        # (The login view returns 400 on invalid credentials.)
        self.client.force_authenticate(None)
        self.assertEqual(self._login(self.NEW_PASSWORD).status_code, 200)
        self.assertEqual(self._login(self.OLD_PASSWORD).status_code, 400)

    def test_existing_jwt_still_valid_after_change(self):
        # Obtain a real access token, change the password, then reuse the SAME
        # token -- the plan requires we do NOT invalidate existing JWTs.
        access = self._login(self.OLD_PASSWORD).data["access"]
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
        resp = self.client.post(
            self.url,
            {"current_password": self.OLD_PASSWORD,
             "new_password": self.NEW_PASSWORD},
        )
        self.assertEqual(resp.status_code, 200, resp.data)
        # Same token still authorizes a protected endpoint after the change.
        me = self.client.get(reverse("me"))
        self.assertEqual(me.status_code, 200)

    def test_wrong_current_password_is_400_and_unchanged(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(
            self.url,
            {"current_password": "not-the-password",
             "new_password": self.NEW_PASSWORD},
        )
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.data["detail"], "Current password is incorrect.")

        self.user.refresh_from_db()
        self.assertTrue(self.user.check_password(self.OLD_PASSWORD))
        self.assertFalse(self.user.check_password(self.NEW_PASSWORD))

    def test_weak_new_password_is_400_and_unchanged(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(
            self.url,
            {"current_password": self.OLD_PASSWORD, "new_password": "123"},
        )
        self.assertEqual(resp.status_code, 400)
        self.assertIn("new_password", resp.data)

        self.user.refresh_from_db()
        self.assertTrue(self.user.check_password(self.OLD_PASSWORD))

    def test_missing_new_password_is_400(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(
            self.url, {"current_password": self.OLD_PASSWORD},
        )
        self.assertEqual(resp.status_code, 400)
        self.assertIn("new_password", resp.data)

    def test_missing_current_password_is_400(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(
            self.url, {"new_password": self.NEW_PASSWORD},
        )
        self.assertEqual(resp.status_code, 400)
        self.assertIn("current_password", resp.data)

    def test_blank_fields_are_400(self):
        self.client.force_authenticate(self.user)
        resp = self.client.post(
            self.url, {"current_password": "", "new_password": ""},
        )
        self.assertEqual(resp.status_code, 400)

    def test_unauthenticated_is_rejected(self):
        resp = self.client.post(
            self.url,
            {"current_password": self.OLD_PASSWORD,
             "new_password": self.NEW_PASSWORD},
        )
        self.assertIn(resp.status_code, (401, 403))
        self.user.refresh_from_db()
        self.assertTrue(self.user.check_password(self.OLD_PASSWORD))


@override_settings(MEDIA_ROOT=MEDIA_ROOT)
class WorkerHistoryProofPhotoTests(APITestCase):
    """Phase G, G3: a hirer browsing a worker sees the proof pictures from
    that worker's previous (completed) jobs.

    GET /api/workers/<id>/ -> recent_jobs[].proof_photos = [{id, image,
    taken_at}]. Photos are deliberately visible to a NON-party here (unlike
    the job detail endpoint), so the geotags and captions are stripped.
    """

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(MEDIA_ROOT, ignore_errors=True)

    def setUp(self):
        from accounts.models import Category, HirerProfile

        self.category = Category.objects.create(name="Plumbing")
        self.hirer_user = User.objects.create_user(
            username="ghirer", phone="+998900000300",
            role=Role.HIRER, password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="gworker", phone="+998900000301",
            role=Role.WORKER, password="x",
        )
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        # A THIRD party: the prospective hirer, not attached to any past job.
        self.viewer = User.objects.create_user(
            username="gviewer", phone="+998900000302",
            role=Role.HIRER, password="x",
        )
        self.url = reverse("worker-detail", args=[self.worker.pk])

    # --- fixtures -------------------------------------------------------
    def _job(self, title, status, days=1):
        from django.utils import timezone
        from jobs.models import Job, JobStatus

        return Job.objects.create(
            hirer=self.hirer, category=self.category, title=title,
            city="Tashkent", days=days, status=status,
            worker=self.worker,
            completed_at=(
                timezone.now() if status == JobStatus.COMPLETED else None
            ),
        )

    def _photo(self, job, day_index=1, geotagged=True):
        from decimal import Decimal

        from jobs.models import JobDay, JobPhoto

        day, _ = JobDay.objects.get_or_create(
            job=job, day_index=day_index,
            defaults={"commission_amount": Decimal("1000")},
        )
        return JobPhoto.objects.create(
            job_day=day,
            image=png_upload(f"proof{job.pk}-{day_index}.png"),
            caption="secret door code 4412" if geotagged else "",
            latitude=Decimal("41.311081") if geotagged else None,
            longitude=Decimal("69.240562") if geotagged else None,
            uploaded_by=self.worker_user,
        )

    def _get(self):
        self.client.force_authenticate(self.viewer)
        resp = self.client.get(self.url)
        self.assertEqual(resp.status_code, 200, resp.data)
        return resp

    def _jobs_by_title(self, resp):
        return {j["title"]: j for j in resp.data["recent_jobs"]}

    # --- tests ----------------------------------------------------------
    def test_completed_job_photos_exposed_with_absolute_urls(self):
        from jobs.models import JobStatus

        job = self._job("Fix sink", JobStatus.COMPLETED)
        self._photo(job)

        entry = self._jobs_by_title(self._get())["Fix sink"]
        self.assertEqual(len(entry["proof_photos"]), 1)
        photo = entry["proof_photos"][0]
        self.assertTrue(photo["image"].startswith("http://"))
        self.assertIn("/media/job_proof/", photo["image"])
        self.assertIn("id", photo)
        self.assertIn("taken_at", photo)

    def test_completed_job_without_photos_returns_empty_list(self):
        from jobs.models import JobStatus

        self._job("No pictures", JobStatus.COMPLETED)
        entry = self._jobs_by_title(self._get())["No pictures"]
        self.assertEqual(entry["proof_photos"], [])

    def test_geotags_and_caption_are_not_exposed(self):
        from jobs.models import JobStatus

        job = self._job("Geotagged", JobStatus.COMPLETED)
        self._photo(job, geotagged=True)

        photo = self._jobs_by_title(self._get())["Geotagged"]["proof_photos"][0]
        self.assertNotIn("latitude", photo)
        self.assertNotIn("longitude", photo)
        self.assertNotIn("caption", photo)
        self.assertEqual(set(photo.keys()), {"id", "image", "taken_at"})

    def test_only_completed_jobs_contribute_photos(self):
        from jobs.models import JobStatus

        in_progress = self._job("Still going", JobStatus.IN_PROGRESS)
        self._photo(in_progress)
        cancelled = self._job("Called off", JobStatus.CANCELLED)
        self._photo(cancelled)
        done = self._job("Finished", JobStatus.COMPLETED)
        self._photo(done)

        jobs = self._jobs_by_title(self._get())
        self.assertEqual(set(jobs), {"Finished"})
        self.assertEqual(len(jobs["Finished"]["proof_photos"]), 1)

    def test_photos_are_flattened_across_days_newest_first_and_capped(self):
        from jobs.models import JobStatus

        job = self._job("Long job", JobStatus.COMPLETED, days=8)
        created = [self._photo(job, day_index=i) for i in range(1, 9)]

        photos = self._jobs_by_title(self._get())["Long job"]["proof_photos"]
        self.assertEqual(len(photos), 6)  # MAX_PROOF_PHOTOS_PER_JOB
        # Newest first: the last six uploaded, in reverse creation order.
        self.assertEqual(
            [p["id"] for p in photos],
            [p.id for p in reversed(created[2:])],
        )

    def test_no_n_plus_one_when_more_completed_jobs_with_photos(self):
        """Adding a second photographed job must not add queries.

        Asserted as exact equality: the prefetch makes the days+photos cost a
        constant 2 queries regardless of how many past jobs there are.
        """
        from django.test.utils import CaptureQueriesContext
        from django.db import connection
        from jobs.models import JobStatus

        first = self._job("Job one", JobStatus.COMPLETED, days=2)
        self._photo(first, day_index=1)
        self._photo(first, day_index=2)

        self.client.force_authenticate(self.viewer)
        with CaptureQueriesContext(connection) as ctx:
            self.client.get(self.url)
        baseline = len(ctx.captured_queries)

        second = self._job("Job two", JobStatus.COMPLETED, days=2)
        self._photo(second, day_index=1)
        self._photo(second, day_index=2)

        with CaptureQueriesContext(connection) as ctx:
            resp = self.client.get(self.url)
        self.assertEqual(len(ctx.captured_queries), baseline)

        jobs = self._jobs_by_title(resp)
        self.assertEqual(len(jobs["Job one"]["proof_photos"]), 2)
        self.assertEqual(len(jobs["Job two"]["proof_photos"]), 2)


class MeWritableFieldsTests(APITestCase):
    """Block-review finding: `PATCH /api/me/` had `role` writable.

    `role` decides which of IsWorker / IsHirer a request satisfies and which
    profile a user owns, so a writable role is straight privilege
    self-assignment. Only the profile fields the product actually edits
    (first/last name, and phone via the change-phone flow) may be written.
    """

    def setUp(self):
        self.user = User.objects.create_user(
            username="+998900000400", phone="+998900000400",
            role=Role.WORKER, password="x", first_name="Ali",
        )
        self.url = reverse("me")
        self.client.force_authenticate(self.user)

    def test_role_cannot_be_changed(self):
        resp = self.client.patch(self.url, {"role": Role.HIRER}, format="json")
        # Read-only fields are ignored rather than rejected; either way the
        # value must NOT be applied.
        self.assertIn(resp.status_code, (200, 400), resp.data)
        self.user.refresh_from_db()
        self.assertEqual(self.user.role, Role.WORKER)
        if resp.status_code == 200:
            self.assertEqual(resp.data["role"], Role.WORKER)

    def test_role_cannot_be_escalated_to_admin(self):
        self.client.patch(self.url, {"role": Role.ADMIN}, format="json")
        self.user.refresh_from_db()
        self.assertEqual(self.user.role, Role.WORKER)

    def test_role_cannot_be_changed_alongside_a_legit_field(self):
        """A permitted edit must not smuggle the role through with it."""
        resp = self.client.patch(
            self.url, {"first_name": "Vali", "role": Role.HIRER},
            format="json",
        )
        self.assertEqual(resp.status_code, 200, resp.data)
        self.user.refresh_from_db()
        self.assertEqual(self.user.first_name, "Vali")
        self.assertEqual(self.user.role, Role.WORKER)

    def test_is_phone_verified_cannot_be_set(self):
        self.client.patch(
            self.url, {"is_phone_verified": True}, format="json")
        self.user.refresh_from_db()
        self.assertFalse(self.user.is_phone_verified)

    def test_id_cannot_be_changed(self):
        original = self.user.pk
        resp = self.client.patch(self.url, {"id": original + 999},
                                 format="json")
        self.assertEqual(resp.status_code, 200, resp.data)
        self.user.refresh_from_db()
        self.assertEqual(self.user.pk, original)

    def test_avatar_cannot_be_set_through_me(self):
        """Avatar bytes only enter through MyAvatarView, which validates and
        renames them; a raw path via /me/ would bypass both."""
        self.client.patch(
            self.url, {"avatar": "avatars/evil.html"}, format="json")
        self.user.refresh_from_db()
        self.assertFalse(self.user.avatar)

    def test_names_are_still_writable(self):
        resp = self.client.patch(
            self.url, {"first_name": "Bek", "last_name": "Yusupov"},
            format="json",
        )
        self.assertEqual(resp.status_code, 200, resp.data)
        self.user.refresh_from_db()
        self.assertEqual(self.user.first_name, "Bek")
        self.assertEqual(self.user.last_name, "Yusupov")


class MePhoneChangeTests(APITestCase):
    """Block-review finding: changing `phone` left `username` on the old number.

    `username` is the USERNAME_FIELD `authenticate()` resolves and is UNIQUE,
    so the drift meant (a) the OLD number still logged into the account and
    (b) the released number could never be registered again (unique collision
    -> 500).
    """

    OLD = "+998900000500"
    NEW = "+998900000501"
    PASSWORD = "phone-pass-123"

    def setUp(self):
        self.user = User.objects.create_user(
            username=self.OLD, phone=self.OLD,
            role=Role.HIRER, password=self.PASSWORD,
        )
        self.url = reverse("me")

    def _change_phone(self, phone):
        self.client.force_authenticate(self.user)
        return self.client.patch(self.url, {"phone": phone}, format="json")

    def _login(self, phone, password=None):
        self.client.force_authenticate(None)
        self.client.credentials()
        return self.client.post(
            reverse("login"),
            {"phone": phone, "password": password or self.PASSWORD},
        )

    def test_changing_phone_updates_username(self):
        resp = self._change_phone(self.NEW)
        self.assertEqual(resp.status_code, 200, resp.data)
        self.user.refresh_from_db()
        self.assertEqual(self.user.phone, self.NEW)
        self.assertEqual(self.user.username, self.NEW)

    def test_old_phone_no_longer_authenticates(self):
        self._change_phone(self.NEW)
        self.assertEqual(self._login(self.OLD).status_code, 400)
        self.assertEqual(self._login(self.NEW).status_code, 200)

    def test_released_phone_can_be_registered_by_a_new_account(self):
        from accounts.models import EmailVerification

        self._change_phone(self.NEW)
        self.client.force_authenticate(None)
        resp = self.client.post(
            reverse("register"),
            {"phone": self.OLD, "email": "newcomer@example.com",
             "password": "brand-new-pass", "role": Role.WORKER},
        )
        self.assertEqual(resp.status_code, 201, resp.data)
        newcomer = User.objects.get(phone=self.OLD)
        self.assertEqual(newcomer.username, self.OLD)
        self.assertNotEqual(newcomer.pk, self.user.pk)
        # Confirm the emailed code to activate, then it logs in as itself.
        code = EmailVerification.objects.get(user=newcomer).code
        verify = self.client.post(
            reverse("verify-email"), {"phone": self.OLD, "code": code},
        )
        self.assertEqual(verify.status_code, 200, verify.data)
        login = self._login(self.OLD, "brand-new-pass")
        self.assertEqual(login.status_code, 200, login.data)
        self.assertEqual(login.data["user"]["id"], newcomer.pk)

    def test_changing_to_a_taken_phone_is_400(self):
        User.objects.create_user(
            username="+998900000502", phone="+998900000502",
            role=Role.WORKER, password="x",
        )
        resp = self._change_phone("+998900000502")
        self.assertEqual(resp.status_code, 400, resp.data)
        self.assertIn("phone", resp.data)
        self.user.refresh_from_db()
        self.assertEqual(self.user.phone, self.OLD)

    def test_changing_to_a_number_held_only_as_a_stale_username_is_400(self):
        """Legacy rows (written before the sync) can hold a released number in
        `username` alone. That must be a clean 400, not an IntegrityError 500.
        """
        User.objects.create_user(
            username="+998900000503", phone="+998900000504",
            role=Role.WORKER, password="x",
        )
        resp = self._change_phone("+998900000503")
        self.assertEqual(resp.status_code, 400, resp.data)
        self.user.refresh_from_db()
        self.assertEqual(self.user.phone, self.OLD)
        self.assertEqual(self.user.username, self.OLD)

    def test_registering_a_number_held_only_as_a_stale_username_is_400(self):
        User.objects.create_user(
            username="+998900000505", phone="+998900000506",
            role=Role.WORKER, password="x",
        )
        self.client.force_authenticate(None)
        resp = self.client.post(
            reverse("register"),
            {"phone": "+998900000505", "email": "stale@example.com",
             "password": "another-pass", "role": Role.WORKER},
        )
        self.assertEqual(resp.status_code, 400, resp.data)

    def test_changing_phone_to_the_same_value_is_a_noop(self):
        resp = self._change_phone(self.OLD)
        self.assertEqual(resp.status_code, 200, resp.data)
        self.user.refresh_from_db()
        self.assertEqual(self.user.username, self.OLD)


class PasswordChangeRevokesRefreshTokensTests(APITestCase):
    """Block-review finding: a stolen refresh token survived a password change.

    REFRESH_TOKEN_LIFETIME is 30 days and rotation is off, so before this fix
    an attacker holding a refresh token kept minting access tokens for a month
    after the victim changed their password. The change now blacklists the
    user's outstanding refresh tokens and returns a fresh pair.
    """

    OLD_PASSWORD = "old-pass-12345"
    NEW_PASSWORD = "new-pass-67890"

    def setUp(self):
        self.user = User.objects.create_user(
            username="+998900000600", phone="+998900000600",
            role=Role.WORKER, password=self.OLD_PASSWORD,
        )
        self.url = reverse("change-password")
        self.refresh_url = reverse("token_refresh")

    def _login(self, password=None):
        resp = self.client.post(
            reverse("login"),
            {"phone": self.user.phone,
             "password": password or self.OLD_PASSWORD},
        )
        self.assertEqual(resp.status_code, 200, resp.data)
        return resp.data

    def _change_password(self, access):
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
        resp = self.client.post(
            self.url,
            {"current_password": self.OLD_PASSWORD,
             "new_password": self.NEW_PASSWORD},
        )
        self.client.credentials()
        return resp

    def test_old_refresh_token_is_rejected_and_new_one_works(self):
        tokens = self._login()
        stolen_refresh = tokens["refresh"]
        # Baseline: the token works before the change.
        self.assertEqual(
            self.client.post(
                self.refresh_url, {"refresh": stolen_refresh}
            ).status_code,
            200,
        )

        resp = self._change_password(tokens["access"])
        self.assertEqual(resp.status_code, 200, resp.data)
        self.assertEqual(resp.data["detail"], "Password changed.")
        self.assertIn("access", resp.data)
        self.assertIn("refresh", resp.data)

        # The pre-change refresh token is dead...
        dead = self.client.post(self.refresh_url, {"refresh": stolen_refresh})
        self.assertEqual(dead.status_code, 401, dead.data)

        # ...while the pair returned by the change keeps the session alive.
        alive = self.client.post(
            self.refresh_url, {"refresh": resp.data["refresh"]})
        self.assertEqual(alive.status_code, 200, alive.data)

        self.client.credentials(
            HTTP_AUTHORIZATION=f"Bearer {resp.data['access']}")
        self.assertEqual(self.client.get(reverse("me")).status_code, 200)

    def test_every_outstanding_session_is_revoked_not_just_the_caller(self):
        """A password change is the response to a compromise: sessions the
        attacker opened on other devices must die too."""
        attacker = self._login()["refresh"]
        victim = self._login()
        self.assertNotEqual(attacker, victim["refresh"])

        self._change_password(victim["access"])

        for label, token in (("attacker", attacker), ("victim", victim["refresh"])):
            with self.subTest(session=label):
                resp = self.client.post(self.refresh_url, {"refresh": token})
                self.assertEqual(resp.status_code, 401, resp.data)

    def test_failed_change_does_not_revoke_anything(self):
        tokens = self._login()
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {tokens['access']}")
        resp = self.client.post(
            self.url,
            {"current_password": "wrong", "new_password": self.NEW_PASSWORD},
        )
        self.assertEqual(resp.status_code, 400)
        self.client.credentials()
        still_good = self.client.post(
            self.refresh_url, {"refresh": tokens["refresh"]})
        self.assertEqual(still_good.status_code, 200, still_good.data)

    def test_other_users_tokens_are_untouched(self):
        other = User.objects.create_user(
            username="+998900000601", phone="+998900000601",
            role=Role.HIRER, password="other-pass-12345",
        )
        other_tokens = self.client.post(
            reverse("login"),
            {"phone": other.phone, "password": "other-pass-12345"},
        ).data

        self._change_password(self._login()["access"])

        resp = self.client.post(
            self.refresh_url, {"refresh": other_tokens["refresh"]})
        self.assertEqual(resp.status_code, 200, resp.data)
