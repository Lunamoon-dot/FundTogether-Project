"""The simulation must reproduce the closed forms when Judges are independent.
    python -m unittest research/test_model.py   (from the repo root: cd research first)
"""
import unittest

import model
import sim

TRIALS = 40_000
TOLERANCE = 0.012  # about 4.8 standard errors at a rate of 0.5


class ClosedForms(unittest.TestCase):
    def test_full_attendance_is_the_majority_formula(self):
        for p in (0.6, 0.7, 0.8, 0.9):
            correct, wrong, void = model.court(p, 0.0)
            self.assertAlmostEqual(correct, 3 * p**2 - 2 * p**3)
            self.assertAlmostEqual(void, 0.0)
            self.assertAlmostEqual(correct + wrong, 1.0)

    def test_known_values(self):
        self.assertAlmostEqual(model.court(0.7, 0.0)[0], 0.784)
        self.assertAlmostEqual(model.court(0.9, 0.0)[0], 0.972)
        self.assertAlmostEqual(model.capture_large_pool(0.3), 0.216)

    def test_capture_tends_to_the_large_pool_formula(self):
        self.assertAlmostEqual(model.capture(3000, 10_000), model.capture_large_pool(0.3), places=3)
        self.assertEqual(model.capture(1, 9), 0.0)
        self.assertEqual(model.capture(9, 9), 1.0)

    def test_probabilities_sum_to_one(self):
        for p in (0.55, 0.8):
            for q in (0.0, 0.2, 0.5):
                for outcome in (model.b0(p, q), model.b1(p, q), model.a1(p, q, 0.8, 0.1)):
                    self.assertAlmostEqual(sum(outcome), 1.0)


class SimulationMatchesClosedForms(unittest.TestCase):
    def assert_close(self, tally, expected):
        for name, value in zip(("correct", "wrong", "failed"), expected):
            self.assertAlmostEqual(tally.rate(name), value, delta=TOLERANCE, msg=name)

    def test_courts(self):
        for p in (0.6, 0.8):
            for q in (0.0, 0.2):
                self.assert_close(sim.run_courts("B0", TRIALS, 1, p, q), model.b0(p, q))
                self.assert_close(sim.run_courts("B1", TRIALS, 1, p, q), model.b1(p, q))
                self.assert_close(
                    sim.run_courts("A1", TRIALS, 1, p, q, appeal_if_wrong=0.8, appeal_if_right=0.1),
                    model.a1(p, q, 0.8, 0.1),
                )

    def test_expected_number_of_courts(self):
        p, q = 0.7, 0.2
        b1 = sim.run_courts("B1", TRIALS, 2, p, q)
        self.assertAlmostEqual(b1.courts / TRIALS, model.expected_courts_b1(p, q), delta=0.02)
        a1 = sim.run_courts("A1", TRIALS, 2, p, q, appeal_if_wrong=0.8, appeal_if_right=0.1)
        self.assertAlmostEqual(a1.courts / TRIALS, model.expected_courts_a1(p, q, 0.8, 0.1), delta=0.02)

    def test_veto(self):
        for truth_good in (True, False):
            for strategic, hostile in ((0.0, 0.0), (0.2, 0.4)):
                args = dict(
                    truth_good=truth_good, backers=20, threshold=0.3, turnout=0.6,
                    backer_accuracy=0.7, strategic=strategic, hostile_share=hostile,
                )
                tally = sim.run_veto(TRIALS, 3, **args)
                self.assertAlmostEqual(tally.rate("correct"), model.veto(**args), delta=TOLERANCE)

    def test_correlation_leaves_one_court_as_accurate_as_one_judge(self):
        # With fully shared judgement and full attendance, a court is exactly one Judge.
        tally = sim.run_courts("B0", TRIALS, 4, p=0.7, q=0.0, rho=1.0)
        self.assertAlmostEqual(tally.rate("correct"), 0.7, delta=TOLERANCE)


if __name__ == "__main__":
    unittest.main()
