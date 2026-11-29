"""cd research && python -m unittest test_design_space.py"""
import unittest

import appeal_model as m
import design_space as d

V11, V13, V15 = (3, "pass", 0, False, 0.0), (3, "extend", 0, False, 0.0), (3, "extend", 2, False, 0.0)


class DesignSpace(unittest.TestCase):
    def test_court_agrees_with_the_published_model(self):
        s = m.seat(False, 0.8, 0.1, 0.2)
        for n, reserves in ((3, 0), (3, 2), (5, 2), (2, 1)):
            for key, value in m.court(n, s, reserves).items():
                self.assertAlmostEqual(d.court(n, s, reserves)[key], value)

    def test_named_rules_reproduce_the_published_versions(self):
        for rule, name in ((V11, "v1.1"), (V13, "v1.3"), (V15, "v1.5")):
            for p, q, a in ((0.8, 0.1, 0.0), (0.7, 0.31, 0.2)):
                bad, refused, _ = d.costs(rule, p, q, a)
                self.assertAlmostEqual(bad, m.paid(False, p, q, a, name, 0))
                self.assertAlmostEqual(refused, 1 - m.paid(True, p, q, 0, name, 0))

    def test_a_cautious_court_never_calls_a_substituted_pass_unanimous(self):
        s = (0.5, 0.2, 0.3)
        plain, cautious = d.court(3, s, 2), d.court(3, s, 2, cautious=True)
        self.assertLess(cautious["unanimous"], plain["unanimous"])
        self.assertAlmostEqual(cautious["unanimous"] + cautious["split"], plain["unanimous"] + plain["split"])
        self.assertAlmostEqual(d.court(3, (0.7, 0.3, 0.0), 2, cautious=True)["unanimous"], 0.7**3)  # nobody absent

    def test_reviewing_every_pass_is_the_appeal_of_the_published_model(self):
        bad, _, seats = d.costs(V15[:4] + (1.0,), 0.8, 0.1, 0.0)
        self.assertAlmostEqual(bad, m.paid(False, 0.8, 0.1, 0.0, "v1.5", 1))
        self.assertGreater(seats, d.costs(V15, 0.8, 0.1, 0.0)[2] + 4)  # nearly five more seats

    def test_front_keeps_only_undominated_rules(self):
        scored = {"a": (1, 1, 1), "b": (2, 2, 2), "c": (0, 3, 1), "d": (1, 1, 1)}
        self.assertEqual(sorted(d.front(scored, lambda v: v)), ["a", "c", "d"])

    def test_findings(self):
        scored = {rule: (d.costs(rule, 0.8, 0.1, 0.0),) for rule in d.RULES}
        on_front = d.front(scored, lambda v: v[0])
        self.assertIn(V13, on_front)
        self.assertIn(V15, on_front)  # no rule of the family beats v1.5 on all three costs
        # Review without an appellant only pays when most submissions are bad work.
        self.assertGreater(d.break_even_bad_share(V15, 0.25), 0.5)


if __name__ == "__main__":
    unittest.main()
