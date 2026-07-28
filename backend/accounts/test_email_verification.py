"""Email verification on registration (spec: 2026-07-23-email-verification-design).

Flow: register creates an INACTIVE user + emails a 6-digit code; the account
cannot log in until POST /auth/verify-email/ confirms the code, which activates
it and returns JWT tokens.
"""
from datetime import timedelta

from django.core import mail
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APITestCase

from accounts.models import EmailVerification, Role, User


class RegisterEmailVerificationTests(APITestCase):
    REGISTER = None  # resolved in setUp

    def setUp(self):
        self.register_url = reverse("register")
        self.verify_url = reverse("verify-email")
        self.resend_url = reverse("resend-code")
        self.payload = {
            "phone": "+998900000100",
            "email": "newuser@example.com",
            "password": "secret-pass-1",
            "role": Role.HIRER,
            "first_name": "Test",
        }

    def _register(self, **overrides):
        data = {**self.payload, **overrides}
        return self.client.post(self.register_url, data, format="json")

    # ---- registration ----------------------------------------------------

    def test_register_creates_inactive_user_and_emails_code(self):
        resp = self._register()
        self.assertEqual(resp.status_code, 201, resp.data)
        # No tokens yet — account not active.
        self.assertNotIn("access", resp.data)
        self.assertEqual(resp.data.get("phone"), self.payload["phone"])

        user = User.objects.get(phone=self.payload["phone"])
        self.assertFalse(user.is_active)
        self.assertFalse(user.is_email_verified)
        self.assertEqual(user.email, self.payload["email"])

        ev = EmailVerification.objects.get(user=user)
        self.assertRegex(ev.code, r"^\d{6}$")

        self.assertEqual(len(mail.outbox), 1)
        self.assertIn(ev.code, mail.outbox[0].body)
        self.assertEqual(mail.outbox[0].to, [self.payload["email"]])

    def test_register_requires_email(self):
        resp = self._register(email="")
        self.assertEqual(resp.status_code, 400)
        self.assertIn("email", resp.data)

    def test_register_rejects_duplicate_email(self):
        User.objects.create_user(
            username="+998900000999", phone="+998900000999",
            role=Role.WORKER, password="x", email="newuser@example.com",
        )
        resp = self._register()
        self.assertEqual(resp.status_code, 400)
        self.assertIn("email", resp.data)

    def test_inactive_user_cannot_login(self):
        self._register()
        resp = self.client.post(
            reverse("login"),
            {"phone": self.payload["phone"], "password": self.payload["password"]},
            format="json",
        )
        # Login is rejected for the not-yet-verified (inactive) account, and no
        # tokens are issued. (The existing serializer answers 400 for any auth
        # failure, inactive included.)
        self.assertEqual(resp.status_code, 400, resp.data)
        self.assertNotIn("access", resp.data)

    def test_reregistering_unverified_phone_resends_instead_of_erroring(self):
        self._register()
        user = User.objects.get(phone=self.payload["phone"])
        old_code = EmailVerification.objects.get(user=user).code
        mail.outbox.clear()

        resp = self._register(email="changed@example.com", password="new-pass-2")
        self.assertEqual(resp.status_code, 201, resp.data)

        # Same account, refreshed data + new code, and email re-sent.
        self.assertEqual(User.objects.filter(phone=self.payload["phone"]).count(), 1)
        user.refresh_from_db()
        self.assertEqual(user.email, "changed@example.com")
        self.assertTrue(user.check_password("new-pass-2"))
        self.assertNotEqual(EmailVerification.objects.get(user=user).code, old_code)
        self.assertEqual(len(mail.outbox), 1)

    # ---- verify ----------------------------------------------------------

    def _code_for(self, phone):
        return EmailVerification.objects.get(user__phone=phone).code

    def test_verify_correct_code_activates_and_returns_tokens(self):
        self._register()
        resp = self.client.post(
            self.verify_url,
            {"phone": self.payload["phone"], "code": self._code_for(self.payload["phone"])},
            format="json",
        )
        self.assertEqual(resp.status_code, 200, resp.data)
        self.assertIn("access", resp.data)
        self.assertIn("refresh", resp.data)

        user = User.objects.get(phone=self.payload["phone"])
        self.assertTrue(user.is_active)
        self.assertTrue(user.is_email_verified)
        self.assertFalse(EmailVerification.objects.filter(user=user).exists())

        # And now login works.
        login = self.client.post(
            reverse("login"),
            {"phone": self.payload["phone"], "password": self.payload["password"]},
            format="json",
        )
        self.assertEqual(login.status_code, 200, login.data)

    def test_verify_wrong_code_increments_attempts(self):
        self._register()
        resp = self.client.post(
            self.verify_url,
            {"phone": self.payload["phone"], "code": "000000"},
            format="json",
        )
        self.assertEqual(resp.status_code, 400)
        ev = EmailVerification.objects.get(user__phone=self.payload["phone"])
        self.assertEqual(ev.attempts, 1)
        self.assertFalse(User.objects.get(phone=self.payload["phone"]).is_active)

    def test_verify_expired_code_rejected(self):
        self._register()
        ev = EmailVerification.objects.get(user__phone=self.payload["phone"])
        ev.expires_at = timezone.now() - timedelta(minutes=1)
        ev.save(update_fields=["expires_at"])
        resp = self.client.post(
            self.verify_url,
            {"phone": self.payload["phone"], "code": ev.code},
            format="json",
        )
        self.assertEqual(resp.status_code, 400)
        self.assertFalse(User.objects.get(phone=self.payload["phone"]).is_active)

    def test_verify_after_max_attempts_rejected_even_if_correct(self):
        self._register()
        ev = EmailVerification.objects.get(user__phone=self.payload["phone"])
        ev.attempts = 5
        ev.save(update_fields=["attempts"])
        resp = self.client.post(
            self.verify_url,
            {"phone": self.payload["phone"], "code": ev.code},
            format="json",
        )
        self.assertEqual(resp.status_code, 400)
        self.assertFalse(User.objects.get(phone=self.payload["phone"]).is_active)

    # ---- resend ----------------------------------------------------------

    def test_resend_after_cooldown_issues_new_code(self):
        self._register()
        ev = EmailVerification.objects.get(user__phone=self.payload["phone"])
        old_code = ev.code
        ev.last_sent_at = timezone.now() - timedelta(seconds=61)
        ev.save(update_fields=["last_sent_at"])
        mail.outbox.clear()

        resp = self.client.post(
            self.resend_url, {"phone": self.payload["phone"]}, format="json"
        )
        self.assertEqual(resp.status_code, 200, resp.data)
        ev.refresh_from_db()
        self.assertNotEqual(ev.code, old_code)
        self.assertEqual(ev.attempts, 0)
        self.assertEqual(len(mail.outbox), 1)

    def test_resend_within_cooldown_is_rate_limited(self):
        self._register()
        resp = self.client.post(
            self.resend_url, {"phone": self.payload["phone"]}, format="json"
        )
        self.assertEqual(resp.status_code, 429, resp.data)
