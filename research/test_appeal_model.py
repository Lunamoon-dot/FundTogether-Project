"""Checks of the appeal model against cases with a known answer.
    cd research && python -m unittest test_appeal_model.py
"""
import unittest

import appeal_model as m


class AppealModel(unittest.TestCase):
    def test_outcomes_of_a_submission_sum_to_one(self):
        for rules in ("v1.1", "v1.2", "v1.3"):
            for a in (0.0, 0.2):
                sub = m.submission(m.seat(False, 0.8, 0.1, a), rules, 0.5, 1.0)
                self.assertAlmostEqual(sum(sub.values()), 1.0)

    def test_v11_is_the_majority_formula_when_everyone_votes(self):
        for p in (0.6, 0.8):
            x = 1 - p  # an honest Judge passes bad work by mistake
            once = 3 * x**2 - 2 * x**3
            self.assertAlmostEqual(m.paid(False, p, 0.0, 0.0, "v1.1", 0), once + (1 - once) * once)

    def test_an_attacker_with_every_ticket_always_wins(self):
        for rules in ("v1.1", "v1.2", "v1.3"):
            self.assertAlmostEqual(m.paid(False, 0.8, 0.1, 1.0, rules, 1), 1.0)

    def test_perfect_judges_never_pay_bad_work_or_refuse_good_work(self):
        for rules in ("v1.1", "v1.2", "v1.3"):
            self.assertAlmostEqual(m.paid(False, 1.0, 0.0, 0.0, rules, 0), 0.0)
            self.assertAlmostEqual(m.paid(True, 1.0, 0.0, 0.0, rules, 0, 1), 1.0)

    def test_v13_three_pass_votes_with_full_attendance(self):
        # One submission, nobody appeals: 3 of 3, or 2 of 3 and at least one of two more.
        p = 0.8
        x = 1 - p
        once = x**3 + 3 * x**2 * p * (1 - p**2)
        sub = m.submission(m.seat(False, p, 0.0, 0.0), "v1.3", 0.0, 0.0)
        self.assertAlmostEqual(sub[m.P], once)

    def test_the_creators_appeal_only_hurts_passive_backers(self):
        for p in (0.7, 0.8, 0.9):
            self.assertGreater(m.paid(False, p, 0.1, 0, "v1.2", 0), m.paid(False, p, 0.1, 0, "v1.1", 0))
            self.assertLess(m.paid(False, p, 0.1, 0, "v1.3", 0), m.paid(False, p, 0.1, 0, "v1.1", 0))

    def test_reserves_change_nothing_when_nobody_is_absent(self):
        for good in (True, False):
            self.assertAlmostEqual(m.paid(good, 0.8, 0.0, 0.1, "v1.5", 0.5), m.paid(good, 0.8, 0.0, 0.1, "v1.3", 0.5))

    def test_court_without_reserves_matches_direct_count(self):
        s = m.seat(True, 0.8, 0.2, 0.0)
        once_pass = sum(pr for (x, y), pr in m.tally(3, s).items() if x >= 2)
        void = sum(pr for (x, y), pr in m.tally(3, s).items() if x < 2 and y < 2)
        got = m.court(3, s)
        self.assertAlmostEqual(got["unanimous"] + got["split"], once_pass * (1 + void))

    def test_reserves_cut_void_courts(self):
        s = m.seat(True, 0.8, 0.3, 0.0)
        self.assertLess(m.court(3, s, 2)[m.V], m.court(3, s)[m.V] / 10)


if __name__ == "__main__":
    unittest.main()
