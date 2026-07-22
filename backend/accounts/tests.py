"""API tests for the profile avatar upload/clear endpoint (Phase F, F2) and
its exposure on UserSerializer / WorkerDetailSerializer."""
import io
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

MEDIA_ROOT = tempfile.mkdtemp(prefix="handsman-accounts-test-media-")


def png_bytes():
    """A real (Pillow-generated) 1x1 PNG so ImageField's content validation
    passes -- hand-rolled PNG bytes are too easy to get subtly wrong."""
    buf = io.BytesIO()
    Image.new("RGB", (1, 1), color=(255, 0, 0)).save(buf, format="PNG")
    return buf.getvalue()


def png_upload(name="avatar.png"):
    return SimpleUploadedFile(name, png_bytes(), content_type="image/png")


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
        big = SimpleUploadedFile(
            "big.png", b"\x00" * (5 * 1024 * 1024 + 1),
            content_type="image/png")
        resp = self.client.post(self.url, {"image": big}, format="multipart")
        self.assertEqual(resp.status_code, 400)
        self.user.refresh_from_db()
        self.assertFalse(self.user.avatar)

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
    the current password, validates the new one, and updates the hash without
    invalidating the caller's existing JWT.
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
