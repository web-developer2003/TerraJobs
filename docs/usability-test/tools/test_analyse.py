"""Tests for the scoring rules in PROTOCOL.md sections 6 and 9.

Run from docs/usability-test/:  python3 -m unittest discover -s tools

Every value below is a hand-worked example or an invented input for a rule. None of it is a
result: real results come only from data/ after a session.
"""
import unittest

import analyse as a


class SusScore(unittest.TestCase):
    # The three worked examples fixed in PROTOCOL.md section 6.
    def test_all_threes_is_50(self):
        self.assertEqual(a.sus_score([3] * 10), 50.0)

    def test_best_answers_is_100(self):
        self.assertEqual(a.sus_score([5, 1] * 5), 100.0)

    def test_mixed_example_is_77_5(self):
        self.assertEqual(a.sus_score([4, 2, 4, 1, 5, 2, 4, 2, 4, 3]), 77.5)

    def test_worst_answers_is_0(self):
        self.assertEqual(a.sus_score([1, 5] * 5), 0.0)

    def test_rejects_wrong_length_or_range(self):
        with self.assertRaises(ValueError):
            a.sus_score([3] * 9)
        with self.assertRaises(ValueError):
            a.sus_score([3] * 9 + [6])


class MedianAndRange(unittest.TestCase):
    def test_odd_count(self):
        self.assertEqual(a.median([50, 100, 77.5]), 77.5)

    def test_even_count(self):
        self.assertEqual(a.median([40, 50, 60, 90]), 55.0)


class Amounts(unittest.TestCase):
    def test_separators_and_currency(self):
        for text in ("45000", "45 000", "45,000", "45.000 so'm", "45 000 so‘m"):
            self.assertEqual(a.parse_amounts(text), [45000], text)

    def test_ming_means_thousand(self):
        self.assertEqual(a.parse_amounts("45 ming"), [45000])
        self.assertEqual(a.parse_amounts("22.5 ming"), [22500])
        self.assertEqual(a.parse_amounts("22,5 ming so'm"), [22500])

    def test_several_amounts(self):
        self.assertEqual(a.parse_amounts("W1 ga 300 000, W2 ga 300000"), [300000, 300000])

    def test_small_numbers_are_not_amounts(self):
        self.assertEqual(a.parse_amounts("2 kunga 300 000"), [300000])

    def test_no_amount(self):
        self.assertEqual(a.parse_amounts("bilmayman"), [])


ANSWERS = """
Rol: W1
SUS: 4 2 4 1 5 2 4 2 4 3
Yordam: T4, t9
Komissiya: 45 000 so'm
A: tez ishladi
B: dalil yuklash joyini topa olmadim
C: ha

Rol: h1
SUS: 1-3, 2-3, 3-3, 4-3, 5-3, 6-3, 7-3, 8-3, 9-3, 10-3
Yordam: yo'q
Ish haqi: 300 ming
Ilova orqali: yo'q
"""


class ParseAnswers(unittest.TestCase):
    def setUp(self):
        self.r = a.parse_answers(ANSWERS)

    def test_roles_found(self):
        self.assertEqual(sorted(self.r), ["H1", "W1"])

    def test_sus_plain_and_numbered(self):
        self.assertEqual(self.r["W1"]["sus"], [4, 2, 4, 1, 5, 2, 4, 2, 4, 3])
        self.assertEqual(self.r["H1"]["sus"], [3] * 10)

    def test_help_tasks(self):
        self.assertEqual(self.r["W1"]["help"], {"T4", "T9"})
        self.assertEqual(self.r["H1"]["help"], set())

    def test_comprehension_fields(self):
        self.assertEqual(self.r["W1"]["commission"], [45000])
        self.assertEqual(self.r["H1"]["wage"], [300000])
        self.assertIs(self.r["H1"]["through_app"], False)

    def test_open_answers(self):
        self.assertEqual(self.r["W1"]["B"], "dalil yuklash joyini topa olmadim")

    def test_bad_sus_names_the_role(self):
        with self.assertRaisesRegex(ValueError, "W2"):
            a.parse_answers("Rol: W2\nSUS: 4 4 4\n")


class HelpLog(unittest.TestCase):
    def test_parses_lines_and_skips_comments(self):
        log = "# vaqt rol vazifa izoh\n15:42 W1 T4 e'lonni topa olmadi; Ish topish bo'limini aytdim\n\n9:05 h1 t10 tasdiqlash tugmasi\n"
        entries = a.parse_help_log(log)
        self.assertEqual([(e["role"], e["task"]) for e in entries], [("W1", "T4"), ("H1", "T10")])

    def test_bad_line_is_an_error(self):
        with self.assertRaises(ValueError):
            a.parse_help_log("W1 yordam berdim\n")


class Scoring(unittest.TestCase):
    def test_rules(self):
        self.assertEqual(a.score("done", False, False), "unaided")
        self.assertEqual(a.score("done", True, False), "assisted")
        self.assertEqual(a.score("done", False, True), "assisted")
        self.assertEqual(a.score("not_done", True, True), "failed")
        self.assertEqual(a.score("blocked", False, False), "blocked")

    def test_t12_against_recorded_commission(self):
        self.assertIs(a.t12_correct([45000], "45000.00"), True)
        self.assertIs(a.t12_correct([45000], "22500.00"), False)
        self.assertIsNone(a.t12_correct([45000], None))
        self.assertIs(a.t12_correct([], "45000.00"), False)

    def test_t13_needs_wage_and_not_through_app(self):
        self.assertIs(a.t13_correct([300000], False, ["300000.00", "300000.00"]), True)
        self.assertIs(a.t13_correct([300000], True, ["300000.00"]), False)
        self.assertIs(a.t13_correct([150000], False, ["300000.00"]), False)
        self.assertIs(a.t13_correct([300000, 200000], False, ["300000.00", "200000.00"]), True)
        self.assertIsNone(a.t13_correct([300000], False, []))


def _task(status, at=None):
    return {"status": status, "at": at, "detail": ""}


EVIDENCE = {
    "since": "2026-01-01T10:00:00+05:00",
    "collected_at": "2026-01-01T11:00:00+05:00",
    "confederates": ["H2"],
    "participants": {
        "H1": {"present": True, "first_at": "2026-01-01T10:00:00+05:00",
               "last_at": "2026-01-01T10:40:00+05:00",
               "tasks": {t: _task("done") for t in a.TASKS["H"]},
               "context": {"wages": {"W1": "300000.00", "W2": "300000.00"}}},
        "H2": {"present": True, "first_at": None, "last_at": None,
               "tasks": {t: _task("done") for t in a.TASKS["H"]}, "context": {"wages": {}}},
        "W1": {"present": True, "first_at": "2026-01-01T10:01:00+05:00",
               "last_at": "2026-01-01T10:31:00+05:00",
               "tasks": {t: _task("done") for t in a.TASKS["W"]},
               "context": {"commission_total": "45000.00"}},
        "W2": {"present": True, "first_at": "2026-01-01T10:02:00+05:00",
               "last_at": "2026-01-01T10:22:00+05:00",
               "tasks": dict({t: _task("done") for t in a.TASKS["W"]},
                             T6=_task("not_done"), T7=_task("blocked"), T9=_task("blocked")),
               "context": {"commission_total": None}},
        "W3": {"present": True, "first_at": "2026-01-01T10:03:00+05:00",
               "last_at": "2026-01-01T10:28:00+05:00",
               "tasks": dict({t: _task("done") for t in a.TASKS["W"]},
                             T2=_task("not_done"), T9=_task("not_done")),
               "context": {"commission_total": "18000.00"}},
    },
    "unmapped_accounts": [], "extra_accounts": [],
}


class Tally(unittest.TestCase):
    def setUp(self):
        answers = a.parse_answers(ANSWERS)
        self.t = a.tally(EVIDENCE, answers, a.parse_help_log("10:05 W1 T2 narxni qayerga yozish\n"))

    def test_confederate_is_not_scored(self):
        self.assertEqual(self.t["scored"], ["H1", "W1", "W2", "W3"])

    def test_counts(self):
        # W1: help on T2 (log) and T4, T9 (self-report) -> 3 assisted, 3 unaided.
        self.assertEqual(self.t["per_participant"]["W1"], {"unaided": 3, "assisted": 3, "failed": 0, "blocked": 0})
        # W2: T6 failed, T7 and T9 blocked.
        self.assertEqual(self.t["per_participant"]["W2"], {"unaided": 3, "assisted": 0, "failed": 1, "blocked": 2})
        # W3: daily rate not 150,000 (T2) and no proof (T9).
        self.assertEqual(self.t["per_participant"]["W3"], {"unaided": 4, "assisted": 0, "failed": 2, "blocked": 0})
        self.assertEqual(self.t["per_participant"]["H1"], {"unaided": 7, "assisted": 0, "failed": 0, "blocked": 0})

    def test_unaided_rate_excludes_blocked(self):
        # attempts = 7 (H1) + 6 (W1) + 4 (W2) + 6 (W3) = 23; unaided = 7 + 3 + 3 + 4 = 17
        self.assertEqual((self.t["unaided"], self.t["attempts"]), (17, 23))

    def test_all_unaided(self):
        self.assertEqual(self.t["all_unaided"], ["H1"])

    def test_sus_only_for_scored_people_who_answered(self):
        self.assertEqual(self.t["sus"], {"H1": 50.0, "W1": 77.5})

    def test_comprehension(self):
        self.assertEqual(self.t["t12"], {"W1": True, "W2": None, "W3": None})
        self.assertEqual(self.t["t13"], {"H1": True})

    def test_session_minutes(self):
        self.assertEqual(self.t["minutes"], {"H1": 40.0, "W1": 30.0, "W2": 20.0, "W3": 25.0})

    def test_absent_participant_is_flagged_not_scored(self):
        import copy
        ev = copy.deepcopy(EVIDENCE)
        ev["participants"]["W3"]["present"] = False
        t = a.tally(ev, {}, [])
        self.assertEqual(t["scored"], ["H1", "W1", "W2"])
        self.assertEqual(t["absent"], ["W3"])

    def test_report_mentions_confederate_and_n(self):
        text = a.render(self.t, EVIDENCE)
        self.assertIn("n = 4", text)
        self.assertIn("confederate", text)
        self.assertIn("17 of 23", text)


if __name__ == "__main__":
    unittest.main()
