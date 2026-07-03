"""Wallet API and payments tests: callback gating, signature verification,
and the top-up state machine / idempotency (extended by later tasks)."""
import base64
import hashlib
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.test import override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from wallet.models import TopUp, Wallet

User = get_user_model()
D = Decimal

CLICK_SECRET = "test-click-secret"
PAYME_KEY = "test-payme-key"

# PAYMENT_CALLBACKS_ENABLED is derived from the keys at settings-import time,
# so tests must override the derived flag explicitly as well.
callbacks_enabled = override_settings(
    CLICK_SECRET_KEY=CLICK_SECRET,
    PAYME_MERCHANT_KEY=PAYME_KEY,
    PAYMENT_CALLBACKS_ENABLED=True,
)


def click_payload(topup, *, click_trans_id="777", amount=None,
                  secret=CLICK_SECRET, sign=True):
    """Build a Click SHOP-API callback payload with a valid (or bad) signature.

    sign_string = md5(click_trans_id + service_id + SECRET_KEY +
                      merchant_trans_id + amount + action + sign_time)
    """
    data = {
        "click_trans_id": str(click_trans_id),
        "service_id": "12345",
        "merchant_trans_id": str(topup.pk),
        "amount": str(amount if amount is not None else topup.amount),
        "action": "1",
        "sign_time": "2026-07-03 12:00:00",
    }
    raw = (data["click_trans_id"] + data["service_id"] + secret
           + data["merchant_trans_id"] + data["amount"] + data["action"]
           + data["sign_time"])
    data["sign_string"] = (
        hashlib.md5(raw.encode()).hexdigest() if sign else "0" * 32
    )
    return data


def payme_auth(key=PAYME_KEY):
    """Payme authenticates with HTTP Basic auth: login 'Paycom', password key."""
    token = base64.b64encode(f"Paycom:{key}".encode()).decode()
    return f"Basic {token}"


class TopUpCallbackTests(APITestCase):
    def setUp(self):
        # Creating a WORKER user auto-creates the Wallet via accounts.signals.
        self.worker = User.objects.create_user(
            username="cbworker", phone="+998900000010", role=Role.WORKER,
            password="x",
        )
        self.wallet = Wallet.objects.get(user=self.worker)
        self.topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("50000"),
            provider=TopUp.Provider.CLICK,
        )
        self.click_url = reverse(
            "wallet-topup-callback", kwargs={"provider": "click"})
        self.payme_url = reverse(
            "wallet-topup-callback", kwargs={"provider": "payme"})

    @override_settings(PAYMENT_CALLBACKS_ENABLED=False)
    def test_unconfigured_callback_returns_503(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup), format="json")
        self.assertEqual(resp.status_code, 503)
        self.assertEqual(
            resp.json()["detail"], "Payment callbacks are not configured.")
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    @callbacks_enabled
    def test_click_bad_signature_returns_403(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup, sign=False),
            format="json")
        self.assertEqual(resp.status_code, 403)
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    @callbacks_enabled
    def test_click_good_signature_credits_wallet(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup), format="json")
        self.assertEqual(resp.status_code, 200)
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PAID)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))

    @callbacks_enabled
    def test_payme_bad_auth_returns_403(self):
        payme_topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("40000"),
            provider=TopUp.Provider.PAYME,
        )
        resp = self.client.post(
            self.payme_url,
            {"transaction_id": "pm-1", "topup_id": payme_topup.pk,
             "amount": "40000"},
            format="json",
            HTTP_AUTHORIZATION=payme_auth("wrong-key"),
        )
        self.assertEqual(resp.status_code, 403)
        payme_topup.refresh_from_db()
        self.assertEqual(payme_topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    @callbacks_enabled
    def test_payme_good_auth_credits_wallet(self):
        payme_topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("40000"),
            provider=TopUp.Provider.PAYME,
        )
        resp = self.client.post(
            self.payme_url,
            {"transaction_id": "pm-1", "topup_id": payme_topup.pk,
             "amount": "40000"},
            format="json",
            HTTP_AUTHORIZATION=payme_auth(),
        )
        self.assertEqual(resp.status_code, 200)
        payme_topup.refresh_from_db()
        self.assertEqual(payme_topup.status, TopUp.Status.PAID)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("40000.00"))

    @callbacks_enabled
    def test_unknown_provider_returns_400(self):
        resp = self.client.post(
            reverse("wallet-topup-callback", kwargs={"provider": "paypal"}),
            {}, format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.json()["detail"], "Unknown provider.")
