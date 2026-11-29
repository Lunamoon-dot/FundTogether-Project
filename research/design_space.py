"""Which court rules are worth having? A search over a family of rules instead of one more
hand-picked version.

A rule is (first court size, what a split PASS does, reserves, whether a substituted vote can
complete a unanimous PASS, share of provisional PASS rulings reviewed without an appellant).
Each rule gets three costs, all to be minimised, and the rules no other rule beats on all
three are printed (the Pareto front):

  bad      bad work is paid, nobody appeals
  refused  good work is refused after both submissions
  seats    Judge seats paid for one submission of good work (the fee bill, in units of one fee)

Each cost is reported at the base point (p = 0.8, q = 0.1, no attacker) and at its worst over
the grid of sensitivity.py. Same assumptions as appeal_model: seats and courts err independently.

    python research/design_space.py
"""
from itertools import product
from math import comb

import appeal_model as m
from sensitivity import A, P, Q

APPEAL_EXTRA = 2  # an appeal court has two more seats than the first court


def court(n, s, reserves=0, cautious=False):
    """appeal_model.court, plus the option that a court in which a reserve's vote was counted
    cannot give a unanimous PASS (it counts as a split one)."""
    quorum = (n + 1) // 2
    once = {"unanimous": 0.0, "split": 0.0, m.F: 0.0, m.V: 0.0}
    present = s[0] + s[1]
    voter = (s[0] / present, s[1] / present, 0.0) if present > 0 else (0.0, 0.0, 1.0)
    for absent in range(n + 1):
        p_absent = comb(n, absent) * (1 - present) ** absent * present ** (n - absent)
        for spare in range(reserves + 1):
            p_spare = comb(reserves, spare) * present**spare * (1 - present) ** (reserves - spare)
            used = min(absent, spare)
            for (x, y), pr in m.tally(n - absent + used, voter).items():
                if x >= quorum:
                    key = "unanimous" if x == n and not (cautious and used) else "split"
                else:
                    key = m.F if y >= quorum else m.V
                once[key] += p_absent * p_spare * pr
    v = once[m.V]
    return {k: (pr * (1 + v) if k != m.V else v * v) for k, pr in once.items()}


def submission(s, rule, appeal):
    """(PASS, FAIL, void) for one submission, and the Judge seats convened for it.
    appeal: probability that someone appeals a provisional PASS."""
    n, split, reserves, cautious, audit = rule
    first = court(n, s, reserves, cautious)
    void = first[m.V]
    seats = float(n)
    if split == "pass":  # a majority is enough (SPEC v1.1)
        provisional, fail = first["unanimous"] + first["split"], first[m.F]
    elif split == "fail":  # anything short of unanimity fails
        provisional, fail = first["unanimous"], first[m.F] + first["split"]
    else:  # two more Judges; one PASS among them completes it (SPEC v1.3)
        more = court(2, s, reserves, False)
        provisional = first["unanimous"] + first["split"] * (more["unanimous"] + more["split"])
        fail = first[m.F] + first["split"] * more[m.F]
        void += first["split"] * more[m.V]
        seats += 2 * first["split"]
    reviewed = audit + (1 - audit) * appeal
    overturn = court(n + APPEAL_EXTRA, s, reserves, False)[m.F]
    seats += (n + APPEAL_EXTRA) * provisional * reviewed
    return provisional * (1 - reviewed * overturn), fail + provisional * reviewed * overturn, void, seats


def costs(rule, p, q, a):
    """(bad work paid with nobody appealing, good work refused, seats for good work)."""
    bad_pass, bad_fail, _, _ = submission(m.seat(False, p, q, a), rule, 0.0)
    good_pass, good_fail, _, seats = submission(m.seat(True, p, q, 0.0), rule, 0.0)
    return bad_pass + bad_fail * bad_pass, 1 - (good_pass + good_fail * good_pass), seats


RULES = [
    rule
    for rule in product((3, 5), ("pass", "extend", "fail"), (0, 1, 2), (False, True), (0.0, 0.1, 0.25, 0.5, 1.0))
    if not (rule[3] and (rule[2] == 0 or rule[1] == "pass"))  # caution needs reserves and unanimity
]
NAMED = {
    (3, "pass", 0, False, 0.0): "v1.1",
    (3, "extend", 0, False, 0.0): "v1.3",
    (3, "extend", 2, False, 0.0): "v1.5",
}


def evaluate(rule):
    base = costs(rule, 0.8, 0.1, 0.0)
    grid = [costs(rule, p, q, a) for p in P for q in Q for a in A]
    return base, tuple(max(point[i] for point in grid) for i in range(3))


def front(scored, pick):
    """Rules that no other rule beats or ties on every cost while beating it on one."""
    keep = []
    for rule, value in scored.items():
        mine = pick(value)
        if not any(
            all(o <= x + 1e-12 for o, x in zip(pick(other), mine)) and any(o < x - 1e-12 for o, x in zip(pick(other), mine))
            for other_rule, other in scored.items()
            if other_rule != rule
        ):
            keep.append(rule)
    return keep


def label(rule):
    n, split, reserves, cautious, audit = rule
    text = f"{n} seats, split->{split:<6} reserves {reserves}{' cautious' if cautious else '         '} audit {audit:4.0%}"
    return f"{text}  {NAMED.get(rule, '')}"


def break_even_bad_share(rule, audit, fee=0.01):
    """Share of submissions that must be bad work for reviewing `audit` of all provisional PASS
    rulings to save backers more than it costs in fees. fee: one Judge's fee over the budget."""
    plain, reviewed = costs(rule, 0.8, 0.1, 0.0), costs(rule[:4] + (audit,), 0.8, 0.1, 0.0)
    return (reviewed[2] - plain[2]) * fee / (plain[0] - reviewed[0])


if __name__ == "__main__":
    scored = {rule: evaluate(rule) for rule in RULES}
    base, worst = (lambda v: v[0]), (lambda v: v[1])
    on_base, on_worst = front(scored, base), front(scored, worst)
    print(f"{len(RULES)} rules; undominated: {len(on_base)} at the base point, {len(on_worst)} at the worst point of the grid.")
    print("No rule is best on all three costs: every gain below is paid for in another column.")
    print()
    print(f"{'':<56} {'base point':<21} worst point of the grid")
    print(f"{'rule':<56} {'bad':>5} {'refused':>7} {'seats':>5}  {'bad':>5} {'refused':>7} {'seats':>5}   undominated")
    shown = [r for r in RULES if r[1] != "fail" and r[2] in (0, 2) and r[4] in (0.0, 0.25, 1.0) and not r[3]]
    shown += [(3, "extend", 2, True, 0.0), (3, "fail", 2, False, 0.0)]
    for rule in sorted(shown, key=lambda r: base(scored[r])[0]):
        (b, g, s), (wb, wg, ws) = scored[rule]
        mark = ("base " if rule in on_base else "     ") + ("worst" if rule in on_worst else "")
        print(f"{label(rule):<56} {b:5.1%} {g:7.1%} {s:5.2f}  {wb:5.1%} {wg:7.1%} {ws:5.2f}   {mark}")
    v15 = (3, "extend", 2, False, 0.0)
    print()
    print("Reviewing PASS rulings without an appellant, on top of v1.5 (fee 1% of the budget per Judge):")
    for audit in (0.1, 0.25, 0.5, 1.0):
        b, g, s = base(scored[v15[:4] + (audit,)])
        print(f"  review {audit:4.0%}: bad work paid {b:.1%}, fee bill {s:.2f} seats; pays for itself only if more than "
              f"{break_even_bad_share(v15, audit):.0%} of submissions are bad work")
