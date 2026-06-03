"""Standalone unit tests for the pure wallet arithmetic.

These run WITHOUT Django installed:

    python3 backend/tests/test_ledger_math.py
    # or
    cd backend && python3 -m unittest tests.test_ledger_math -v

ledger_math is the single source of truth for how balances change, so proving
it correct in isolation gives us high confidence in the money flow even before
the Django layer is wired to a database.
"""
import os
import sys
import unittest
from decimal import Decimal

# Make `wallet` importable when run as a standalone script.
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

from wallet import ledger_math as lm  # noqa: E402
from wallet.ledger_math import Balances  # noqa: E402

D = Decimal


class CommissionTests(unittest.TestCase):
    def test_single_day(self):
        # 150,000/day at 15% = 22,500
        self.assertEqual(lm.commission_for(150000, 1, D("0.15")), D("22500"))

    def test_multi_day(self):
        # 150,000/day * 2 days * 15% = 45,000
        self.assertEqual(lm.commission_for(150000, 2, D("0.15")), D("45000"))

    def test_loyal_rate(self):
        self.assertEqual(lm.commission_for(150000, 1, D("0.10")), D("15000"))

    def test_rounding_to_whole_som(self):
        # 133,333/day at 15% = 19,999.95 -> 20,000
        self.assertEqual(lm.commission_for(133333, 1, D("0.15")), D("20000"))


class OperationTests(unittest.TestCase):
    def setUp(self):
        self.zero = Balances(D("0"), D("0"))

    def test_topup_increases_available(self):
        b = lm.apply_operation(self.zero, lm.TOPUP, 100000)
        self.assertEqual((b.available, b.reserved), (D("100000"), D("0")))
        self.assertEqual(b.total, D("100000"))

    def test_reserve_moves_available_to_reserved(self):
        b = Balances(D("100000"), D("0"))
        b = lm.apply_operation(b, lm.RESERVE, 30000)
        self.assertEqual((b.available, b.reserved), (D("70000"), D("30000")))
        self.assertEqual(b.total, D("100000"))  # total unchanged by reserve

    def test_capture_reduces_reserved_and_total(self):
        b = Balances(D("70000"), D("30000"))
        b = lm.apply_operation(b, lm.CAPTURE, 10000)
        self.assertEqual((b.available, b.reserved), (D("70000"), D("20000")))
        self.assertEqual(b.total, D("90000"))  # platform kept 10,000

    def test_release_returns_reserved_to_available(self):
        b = Balances(D("70000"), D("20000"))
        b = lm.apply_operation(b, lm.RELEASE, 20000)
        self.assertEqual((b.available, b.reserved), (D("90000"), D("0")))

    def test_refund_reduces_available(self):
        b = Balances(D("90000"), D("0"))
        b = lm.apply_operation(b, lm.REFUND, 40000)
        self.assertEqual((b.available, b.reserved), (D("50000"), D("0")))

    def test_negative_adjustment(self):
        b = Balances(D("50000"), D("0"))
        b = lm.apply_operation(b, lm.ADJUSTMENT, D("-5000"))
        self.assertEqual(b.available, D("45000"))


class GuardTests(unittest.TestCase):
    def test_cannot_reserve_more_than_available(self):
        b = Balances(D("10000"), D("0"))
        with self.assertRaises(lm.LedgerMathError):
            lm.apply_operation(b, lm.RESERVE, 20000)

    def test_cannot_capture_more_than_reserved(self):
        b = Balances(D("0"), D("5000"))
        with self.assertRaises(lm.LedgerMathError):
            lm.apply_operation(b, lm.CAPTURE, 6000)

    def test_cannot_release_more_than_reserved(self):
        b = Balances(D("0"), D("5000"))
        with self.assertRaises(lm.LedgerMathError):
            lm.apply_operation(b, lm.RELEASE, 6000)

    def test_cannot_refund_more_than_available(self):
        b = Balances(D("1000"), D("0"))
        with self.assertRaises(lm.LedgerMathError):
            lm.apply_operation(b, lm.REFUND, 2000)

    def test_negative_amount_rejected(self):
        with self.assertRaises(lm.LedgerMathError):
            lm.apply_operation(self_zero := Balances(D("0"), D("0")),
                               lm.TOPUP, -5)

    def test_adjustment_cannot_go_negative(self):
        b = Balances(D("100"), D("0"))
        with self.assertRaises(lm.LedgerMathError):
            lm.apply_operation(b, lm.ADJUSTMENT, D("-200"))


class FullJobLifecycleTests(unittest.TestCase):
    """Replays the money flow of a real 2-day job end to end."""

    def test_two_day_job_completed(self):
        rate = D("0.15")
        per_day = lm.commission_for(150000, 1, rate)   # 22,500
        total = per_day * 2                             # 45,000

        b = Balances(D("0"), D("0"))
        b = lm.apply_operation(b, lm.TOPUP, 60000)      # worker tops up
        b = lm.apply_operation(b, lm.RESERVE, total)    # attach: reserve 45k
        self.assertEqual((b.available, b.reserved), (D("15000"), D("45000")))

        b = lm.apply_operation(b, lm.CAPTURE, per_day)  # day 1 confirmed
        b = lm.apply_operation(b, lm.CAPTURE, per_day)  # day 2 confirmed
        # All commission captured; worker keeps the 15k they didn't need.
        self.assertEqual((b.available, b.reserved), (D("15000"), D("0")))
        self.assertEqual(b.total, D("15000"))

    def test_two_day_job_cancelled_after_one_day(self):
        rate = D("0.15")
        per_day = lm.commission_for(150000, 1, rate)   # 22,500
        total = per_day * 2

        b = Balances(D("0"), D("0"))
        b = lm.apply_operation(b, lm.TOPUP, 60000)
        b = lm.apply_operation(b, lm.RESERVE, total)
        b = lm.apply_operation(b, lm.CAPTURE, per_day)   # day 1 worked
        # Cancel: release the remaining (uncaptured) commission for day 2.
        remaining = total - per_day
        b = lm.apply_operation(b, lm.RELEASE, remaining)
        # Worker paid only for the day actually worked.
        self.assertEqual(b.reserved, D("0"))
        self.assertEqual(b.total, D("37500"))  # 60000 - 22500 captured


if __name__ == "__main__":
    unittest.main(verbosity=2)
