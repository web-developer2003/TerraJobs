"""Project-wide DRF exception handler tests (overhaul Task 21): domain
errors must surface as meaningful 4xx JSON, never 500."""
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.test import SimpleTestCase, override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from config.exception_handler import custom_exception_handler
from jobs import services as job_services
from jobs.exceptions import JobError
from wallet import services as wallet_services
from wallet.exceptions import (
    AmountMismatch,
    DuplicateOperation,
    InsufficientFunds,
    InvalidAmount,
    InvalidTopUpState,
)
from wallet.models import TopUp, Wallet
from wallet.tests import CLICK_SECRET, click_payload

User = get_user_model()
D = Decimal

callbacks_enabled = override_settings(
    CLICK_SECRET_KEY=CLICK_SECRET,
    PAYMENT_CALLBACKS_ENABLED=True,
)


class HandlerMappingTests(SimpleTestCase):
    """The mapping itself, exercised directly as a function."""

    def _status_for(self, exc):
        return custom_exception_handler(exc, context={}).status_code

    def test_domain_exceptions_map_to_4xx(self):
        self.assertEqual(self._status_for(InsufficientFunds("x")), 402)
        self.assertEqual(self._status_for(InvalidAmount("x")), 400)
        self.assertEqual(self._status_for(AmountMismatch("x")), 400)
        self.assertEqual(self._status_for(DuplicateOperation("x")), 409)
        self.assertEqual(self._status_for(InvalidTopUpState("x")), 409)
        self.assertEqual(self._status_for(JobError("x")), 400)

    def test_detail_is_the_exception_text(self):
        resp = custom_exception_handler(JobError("boom"), context={})
        self.assertEqual(resp.data, {"detail": "boom"})

    def test_other_exceptions_fall_through_to_drf_default(self):
        from rest_framework.exceptions import NotFound
        resp = custom_exception_handler(NotFound(), context={})
        self.assertEqual(resp.status_code, 404)

    def test_unknown_exception_returns_none(self):
        resp = custom_exception_handler(ValueError("oops"), context={})
        self.assertIsNone(resp)


class DomainErrorApiTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="errhirer", phone="+998900000050", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="errworker", phone="+998900000051", role=Role.WORKER,
            password="x",
        )
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.worker.daily_rate = D("150000")
        self.worker.save(update_fields=["daily_rate"])
        self.wallet = Wallet.objects.get(user=self.worker_user)

    def _post_job(self, days=1):
        return job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=days,
        )

    def test_apply_with_empty_wallet_returns_400_with_detail(self):
        job = self._post_job()
        self.client.force_authenticate(self.worker_user)
        resp = self.client.post(reverse("job-apply", args=[job.pk]))
        self.assertEqual(resp.status_code, 400)
        self.assertIn("Cannot apply", resp.json()["detail"])

    def test_insufficient_funds_on_day_confirm_returns_402(self):
        wallet_services.top_up(self.wallet, D("60000"), reference="err-seed")
        job = self._post_job(days=1)
        job = job_services.attach_worker(job=job, worker_profile=self.worker)
        day = job.work_days.get(day_index=1)
        job_services.mark_proof_uploaded(job_day=day)
        # Tamper the reserve so the capture genuinely lacks funds — before
        # this task the API crashed with a 500 here.
        Wallet.objects.filter(pk=self.wallet.pk).update(reserved=D("0"))
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(reverse("job-day-confirm", args=[day.pk]))
        self.assertEqual(resp.status_code, 402)
        self.assertIn("Cannot capture", resp.json()["detail"])

    @callbacks_enabled
    def test_callback_amount_mismatch_returns_400(self):
        topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("50000"),
            provider=TopUp.Provider.CLICK,
        )
        url = reverse("wallet-topup-callback", kwargs={"provider": "click"})
        resp = self.client.post(
            url, click_payload(topup, amount="10"), format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertIn("does not match", resp.json()["detail"])
        topup.refresh_from_db()
        self.assertEqual(topup.status, TopUp.Status.PENDING)

    @callbacks_enabled
    def test_callback_replay_with_different_txn_returns_409(self):
        topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("50000"),
            provider=TopUp.Provider.CLICK,
        )
        url = reverse("wallet-topup-callback", kwargs={"provider": "click"})
        first = self.client.post(
            url, click_payload(topup, click_trans_id="801"), format="json")
        self.assertEqual(first.status_code, 200)
        replay = self.client.post(
            url, click_payload(topup, click_trans_id="802"), format="json")
        self.assertEqual(replay.status_code, 409)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))  # once only
