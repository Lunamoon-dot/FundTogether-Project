"""Kiểm tra công cụ phân tích bằng dữ liệu có kết quả biết trước, và kiểm tra bộ vụ xét.
    cd research/pilot && python -m unittest test_analyze.py
"""
import json
import os
import re
import unittest

import analyze

HERE = os.path.dirname(os.path.abspath(__file__))
ANSWERS = {"a": {"truth": "PASS", "difficulty": 1}, "b": {"truth": "FAIL", "difficulty": 3},
           "c": {"truth": "PASS", "difficulty": 2}, "d": {"truth": "FAIL", "difficulty": 1}}


def person(name, votes):
    return {"participant": name, "answers": [{"id": k, "vote": v, "seconds": 30} for k, v in votes.items()]}


class Analyse(unittest.TestCase):
    def test_counts(self):
        out = analyze.analyse([
            person("x", {"a": "PASS", "b": "FAIL", "c": "PASS", "d": "FAIL"}),  # all right
            person("y", {"a": "PASS", "b": "PASS", "c": "FAIL", "d": "FAIL"}),  # two wrong
        ], ANSWERS)
        self.assertEqual(out["accuracy"][:2], (6, 8))
        self.assertEqual(out["good_work"][:2], (3, 4))
        self.assertEqual(out["bad_work"][:2], (3, 4))
        self.assertEqual(out["by_difficulty"][3][:2], (1, 2))
        self.assertEqual(out["by_participant"], {"x": (4, 4), "y": (2, 4)})
        self.assertEqual(out["both_wrong"], (0.0, 0.0))

    def test_shared_errors_show_up(self):
        same = {"a": "FAIL", "b": "FAIL", "c": "PASS", "d": "FAIL"}  # both wrong on a only
        seen, independent = analyze.analyse([person("x", same), person("y", same)], ANSWERS)["both_wrong"]
        self.assertAlmostEqual(seen, 0.25)
        self.assertAlmostEqual(independent, 0.0625)

    def test_wilson_interval(self):
        low, high = analyze.wilson(8, 10)
        self.assertAlmostEqual(low, 0.490, places=3)
        self.assertAlmostEqual(high, 0.943, places=3)
        self.assertEqual(analyze.wilson(0, 0), (0.0, 1.0))


class CaseSet(unittest.TestCase):
    def test_every_case_has_an_answer_and_the_set_is_balanced(self):
        answers = json.load(open(os.path.join(HERE, "answers.json"), encoding="utf-8"))["answers"]
        source = open(os.path.join(HERE, "cases.js"), encoding="utf-8").read()
        ids = re.findall(r"id: '(c\d+)'", source)
        self.assertEqual(sorted(ids), sorted(answers))
        self.assertEqual(len(ids), len(set(ids)))
        truths = [a["truth"] for a in answers.values()]
        self.assertEqual(truths.count("PASS"), truths.count("FAIL"))
        self.assertNotIn("truth", source)  # the judging page never loads the answers


if __name__ == "__main__":
    unittest.main()
