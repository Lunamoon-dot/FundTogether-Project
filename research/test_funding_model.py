"""Checks of the funding comparison against cases with a known answer.
    cd research && python -m unittest test_funding_model.py
"""
import unittest

import funding_model as m


class FundingModel(unittest.TestCase):
    def test_one_milestone_makes_the_two_modes_the_same(self):
        self.assertEqual(m.locked_capital(1, "whole"), m.locked_capital(1, "staged"))
        self.assertAlmostEqual(m.completion(1, 0.03, 0.5, "whole"), m.completion(1, 0.03, 0.5, "staged"))
        self.assertAlmostEqual(m.bad_money_paid(1, 0.07, 0.9, "whole"), m.bad_money_paid(1, 0.07, 0.9, "staged"))

    def test_rounds_that_always_fill_and_blind_backers_make_them_the_same(self):
        self.assertAlmostEqual(m.completion(4, 0.03, 1.0, "whole"), m.completion(4, 0.03, 1.0, "staged"))
        self.assertAlmostEqual(m.expected_paid(4, 0.03, 1.0, "whole"), m.expected_paid(4, 0.03, 1.0, "staged"))
        self.assertAlmostEqual(m.bad_money_paid(4, 0.07, 0.0, "whole"), m.bad_money_paid(4, 0.07, 0.0, "staged"))

    def test_known_values(self):
        self.assertEqual(m.locked_capital(4, "whole"), 10)
        self.assertEqual(m.locked_capital(4, "staged"), 4)
        self.assertAlmostEqual(m.completion(3, 0.0, 0.5, "staged"), 0.25)
        self.assertAlmostEqual(m.bad_money_paid(2, 0.1, 0.0, "whole"), 0.1 + 0.01)
        self.assertAlmostEqual(m.bad_money_paid(2, 0.1, 1.0, "staged"), 0.1)
        self.assertAlmostEqual(m.expected_paid(2, 0.0, 0.5, "staged"), 1.5)

    def test_staged_never_pays_more_for_bad_work_and_never_completes_more_often(self):
        for d in (0.0, 0.3, 1.0):
            self.assertLessEqual(m.bad_money_paid(5, 0.2, d, "staged"), m.bad_money_paid(5, 0.2, d, "whole") + 1e-12)
        for rho in (0.4, 1.0):
            self.assertLessEqual(m.completion(5, 0.05, rho, "staged"), m.completion(5, 0.05, rho, "whole") + 1e-12)


if __name__ == "__main__":
    unittest.main()
