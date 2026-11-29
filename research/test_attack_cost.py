"""cd research && python -m unittest test_attack_cost.py"""
import unittest

import appeal_model as m
import attack_cost as c


class AttackCost(unittest.TestCase):
    def test_paid_agrees_with_the_court_model(self):
        for a in (0.0, 0.2, 0.3):
            for vigilance in (0.0, 0.3, 1.0):
                for p, q in ((0.8, 0.1), (0.67, 0.31)):
                    self.assertAlmostEqual(
                        c.campaign(p, q, a, vigilance)[0], m.paid(False, p, q, a, "v1.5", vigilance)
                    )

    def test_each_court_distribution_sums_to_one(self):
        for n in (2, 3, 5):
            self.assertAlmostEqual(sum(c.court(n, 0.8, 0.1, 0.2).values()), 1.0)

    def test_nothing_is_lost_without_tickets_or_without_an_appeal(self):
        self.assertEqual(c.campaign(0.8, 0.1, 0.0, 1.0)[1], 0.0)
        self.assertEqual(c.campaign(0.8, 0.1, 0.3, 0.0)[1], 0.0)

    def test_a_cheat_holding_every_ticket_is_always_paid_and_never_slashed(self):
        # The appeal court too is made of the cheat's own wallets, so it never overturns.
        paid, _, lost = c.submission(0.8, 0.1, 1.0, 1.0)
        self.assertAlmostEqual(paid, 1.0)
        self.assertAlmostEqual(lost, 0.0)

    def test_the_loss_is_bounded_by_five_stakes(self):
        for a in (0.1, 0.3, 0.5, 0.9):
            self.assertLess(c.submission(0.8, 0.1, a, 1.0)[2], 5 * c.STAKE_RATE)

    def test_findings(self):
        # Bad work with no tickets earned 8.3% of the budget for nothing; a 10% deposit ends that.
        self.assertAlmostEqual(c.deposit_to_deter(0.8, 0.1, 0.0, 0.0), 0.090, places=3)
        self.assertLess(c.deposit_to_deter(0.8, 0.1, 0.0, 0.0), 0.10)
        # It does not deter weaker Judges or a cheat who also holds tickets.
        self.assertGreater(c.deposit_to_deter(0.67, 0.1, 0.0, 0.0), 0.10)
        self.assertGreater(c.deposit_to_deter(0.8, 0.1, 0.1, 0.0), 0.10)
        # Slashing never outweighs the gain, even when every PASS is appealed.
        for a in (0.1, 0.2, 0.3, 0.5):
            paid, lost = c.campaign(0.8, 0.1, a, 1.0)
            self.assertGreater(paid, lost)


if __name__ == "__main__":
    unittest.main()
