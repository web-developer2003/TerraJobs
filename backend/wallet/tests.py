"""Wallet API and payments tests: callback gating, signature verification,
and the top-up state machine / idempotency (extended by later tasks)."""
import base64
import hashlib
import threading
from decimal import Decimal
from unittest import mock

from django.contrib.auth import get_user_model
from django.db import IntegrityError, connection, transaction
from django.test import TestCase, TransactionTestCase, override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Role
from wallet import payments, services as wallet_services
from wallet.exceptions import AmountMismatch, InvalidTopUpState
from wallet.models import LedgerEntry, TopUp, Wallet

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

    @callbacks_enabled
    def test_click_infinite_amount_returns_400(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup, amount="Inf"),
            format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.json()["detail"], "Invalid amount.")
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    @callbacks_enabled
    def test_click_nan_amount_returns_400(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup, amount="NaN"),
            format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.json()["detail"], "Invalid amount.")
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    @callbacks_enabled
    def test_click_negative_amount_returns_400(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup, amount="-5"),
            format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.json()["detail"], "Invalid amount.")
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    @callbacks_enabled
    def test_click_zero_amount_returns_400(self):
        resp = self.client.post(
            self.click_url, click_payload(self.topup, amount="0"),
            format="json")
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(resp.json()["detail"], "Invalid amount.")
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))


class ConfirmTopUpStateMachineTests(TestCase):
    """Service-level tests for the hardened confirm_topup (Task 18).

    View-level 4xx mapping of these exceptions is Task 21's DRF handler.
    """

    def setUp(self):
        self.worker = User.objects.create_user(
            username="smworker", phone="+998900000020", role=Role.WORKER,
            password="x",
        )
        self.wallet = Wallet.objects.get(user=self.worker)
        self.topup = TopUp.objects.create(
            wallet=self.wallet, amount=D("50000"),
            provider=TopUp.Provider.CLICK,
        )

    def _confirm(self, transaction_id="txn-1", amount=None):
        return payments.confirm_topup(
            self.topup,
            provider_amount=amount if amount is not None else D("50000"),
            transaction_id=transaction_id,
        )

    def test_confirm_marks_paid_and_credits_with_pk_reference(self):
        topup = self._confirm()
        self.assertEqual(topup.status, TopUp.Status.PAID)
        self.assertEqual(topup.provider_transaction_id, "txn-1")
        self.assertIsNotNone(topup.paid_at)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))
        # Idempotency is keyed on the TopUp pk, NOT the provider txn id.
        self.assertEqual(
            LedgerEntry.objects.filter(
                reference=f"topup-{self.topup.pk}").count(),
            1,
        )

    def test_replay_same_transaction_is_noop(self):
        self._confirm("txn-1")
        topup = self._confirm("txn-1")  # provider retried: replay-safe
        self.assertEqual(topup.status, TopUp.Status.PAID)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))
        self.assertEqual(
            LedgerEntry.objects.filter(
                reference=f"topup-{self.topup.pk}").count(),
            1,
        )

    def test_replay_with_different_transaction_rejected(self):
        self._confirm("txn-1")
        with self.assertRaises(InvalidTopUpState):
            self._confirm("txn-2")
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("50000.00"))  # once only

    def test_amount_mismatch_rejected(self):
        with self.assertRaises(AmountMismatch):
            self._confirm(amount=D("999999"))
        self.topup.refresh_from_db()
        self.assertEqual(self.topup.status, TopUp.Status.PENDING)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    def test_failed_topup_cannot_be_resurrected(self):
        self.topup.status = TopUp.Status.FAILED
        self.topup.save(update_fields=["status"])
        with self.assertRaises(InvalidTopUpState):
            self._confirm()
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    def test_cancelled_topup_cannot_be_resurrected(self):
        self.topup.status = TopUp.Status.CANCELLED
        self.topup.save(update_fields=["status"])
        with self.assertRaises(InvalidTopUpState):
            self._confirm()
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("0.00"))

    def test_duplicate_provider_transaction_id_blocked_by_constraint(self):
        self._confirm("dup-1")
        other = TopUp.objects.create(
            wallet=self.wallet, amount=D("10000"),
            provider=TopUp.Provider.CLICK,
        )
        other.provider_transaction_id = "dup-1"
        with self.assertRaises(IntegrityError):
            with transaction.atomic():
                other.save(update_fields=["provider_transaction_id"])


class ApplyIdempotencyTests(TestCase):
    """Duplicate-reference behaviour of the core _apply mutation (Task 19)."""

    def setUp(self):
        self.worker = User.objects.create_user(
            username="idemworker", phone="+998900000021", role=Role.WORKER,
            password="x",
        )
        self.wallet = Wallet.objects.get(user=self.worker)

    def test_sequential_duplicate_reference_returns_same_entry(self):
        entry1 = wallet_services.top_up(
            self.wallet, D("30000"), reference="seq-1")
        entry2 = wallet_services.top_up(
            self.wallet, D("30000"), reference="seq-1")
        self.assertEqual(entry1.pk, entry2.pk)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("30000.00"))

    def test_lost_insert_race_returns_winning_entry(self):
        """Deterministic simulation of the race: both pre-insert reference
        checks miss, the unique index rejects the insert, and _apply must
        recover by returning the winner's entry with balances untouched."""
        winner = wallet_services.top_up(
            self.wallet, D("30000"), reference="race-1")
        with mock.patch(
            "wallet.services._existing_entry",
            side_effect=[None, None, winner],
        ):
            entry = wallet_services.top_up(
                self.wallet, D("30000"), reference="race-1")
        self.assertEqual(entry.pk, winner.pk)
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.available, D("30000.00"))  # not doubled
        self.assertEqual(
            LedgerEntry.objects.filter(reference="race-1").count(), 1)


class ApplyConcurrencyTests(TransactionTestCase):
    """Two real threads race the same idempotency reference: exactly one
    ledger entry may be written and both callers must receive it."""

    def setUp(self):
        self.worker = User.objects.create_user(
            username="raceworker", phone="+998900000022", role=Role.WORKER,
            password="x",
        )
        self.wallet = Wallet.objects.get(user=self.worker)
        wallet_services.top_up(self.wallet, D("50000"), reference="race-seed")

    def test_threads_same_reference_debit_once(self):
        barrier = threading.Barrier(2)
        results, errors = [], []

        def run():
            try:
                barrier.wait(timeout=5)
                # SQLite shared-cache in-memory test DB serializes writers with
                # table-level locks; retry on OperationalError (busy/locked) so
                # both threads eventually succeed. On PostgreSQL the write lock
                # from select_for_update() serializes them without retrying.
                from django.db import OperationalError as DBOperationalError
                import time
                for attempt in range(10):
                    try:
                        entry = wallet_services.reserve_commission(
                            self.wallet, D("10000"), job=None,
                            reference="race-reserve-1",
                        )
                        results.append(entry.pk)
                        break
                    except DBOperationalError:
                        # SQLite busy: the other thread holds the write lock;
                        # close the broken connection and retry after a short
                        # sleep so the winner can commit.
                        connection.close()
                        time.sleep(0.05 * (attempt + 1))
                else:
                    errors.append(RuntimeError("Exceeded retry limit"))
            except Exception as exc:  # report, don't hang the test
                errors.append(exc)
            finally:
                connection.close()  # each thread owns its DB connection

        threads = [threading.Thread(target=run) for _ in range(2)]
        for t in threads:
            t.start()
        for t in threads:
            t.join(timeout=15)

        self.assertEqual(errors, [])
        self.assertEqual(len(results), 2)
        self.assertEqual(results[0], results[1])
        self.wallet.refresh_from_db()
        self.assertEqual(self.wallet.reserved, D("10000.00"))
        self.assertEqual(self.wallet.available, D("40000.00"))
        self.assertEqual(
            LedgerEntry.objects.filter(reference="race-reserve-1").count(), 1)
