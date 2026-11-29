"""Exact outcome of one milestone under the court rules of SPEC v1.1, v1.2, v1.3 and v1.5.

Each seat independently gives a PASS vote, a FAIL vote or no valid vote. An honest Judge is
right with probability p and absent with probability q; an attacker who holds a share `a` of
the tickets always votes PASS. Independence between seats and between courts is assumed, so
every figure about what a second court corrects is an upper bound.

v1.5 is v1.3 with two reserve Judges per court: the first n votes in ticket order count, so a
reserve's vote replaces a seat that gave none. A reserve is assumed to behave like any Judge.

    python research/appeal_model.py
"""

from math import comb

P, F, V = "P", "F", "V"
RESERVES = 2


def seat(good, p, q, a):
    """Probabilities that one seat votes PASS, votes FAIL, or gives no valid vote."""
    right = p if good else 1 - p
    return a + (1 - a) * (1 - q) * right, (1 - a) * (1 - q) * (1 - right), (1 - a) * q


def tally(n, s):
    """Distribution of (PASS votes, FAIL votes) over n seats."""
    out = {(0, 0): 1.0}
    for _ in range(n):
        nxt = {}
        for (x, y), pr in out.items():
            for dx, dy, pv in ((1, 0, s[0]), (0, 1, s[1]), (0, 0, s[2])):
                nxt[(x + dx, y + dy)] = nxt.get((x + dx, y + dy), 0.0) + pr * pv
        out = nxt
    return out


def court(n, s, reserves=0):
    """One court of n seats with a quorum of (n + 1) // 2, formed again once when void.
    With reserves, the votes of the first n Judges present among n + reserves count.
    Returns {PASS-unanimous, PASS-split, FAIL, void twice}."""
    quorum = (n + 1) // 2
    once = {"unanimous": 0.0, "split": 0.0, F: 0.0, V: 0.0}
    present = s[0] + s[1]
    voter = (s[0] / present, s[1] / present, 0.0) if present > 0 else (0.0, 0.0, 1.0)
    total = n + reserves
    for k in range(total + 1):
        shows = comb(total, k) * present**k * (1 - present) ** (total - k)
        for (x, y), pr in tally(min(n, k), voter).items():
            key = ("unanimous" if x == n else "split") if x >= quorum else F if y >= quorum else V
            once[key] += shows * pr
    v = once[V]
    return {k: (pr * (1 + v) if k != V else v * v) for k, pr in once.items()}


def submission(s, rules, appeal_pass, appeal_fail):
    """Probabilities that one submission ends PASS, FAIL, or ends the campaign (void twice)."""
    r = RESERVES if rules == "v1.5" else 0
    first = court(3, s, r)
    out = {P: 0.0, F: 0.0, V: first[V]}
    if rules in ("v1.3", "v1.5"):
        # A PASS needs three PASS votes: a split PASS draws two more Judges.
        more = court(2, s, r)
        provisional = first["unanimous"] + first["split"] * (more["unanimous"] + more["split"])
        out[F] = first[F] + first["split"] * more[F]
        out[V] += first["split"] * more[V]
        # Anyone may appeal a PASS to five new Judges; three FAIL votes overturn it.
        overturn = court(5, s, r)[F]
        out[P] = provisional * (1 - appeal_pass * overturn)
        out[F] += provisional * appeal_pass * overturn
        return out
    passed = first["unanimous"] + first["split"]
    if rules == "v1.1":
        out[P], out[F] = passed, first[F]
        return out
    # v1.2: either ruling may be appealed to three new Judges, whose ruling is final.
    second = court(3, s)
    to_fail, to_pass = second[F], second["unanimous"] + second["split"]
    out[P] = passed * (1 - appeal_pass * to_fail) + first[F] * appeal_fail * to_pass
    out[F] = first[F] * (1 - appeal_fail * to_pass) + passed * appeal_pass * to_fail
    return out


def paid(good, p, q, a, rules, vigilance, griefing=0.0):
    """Probability that the milestone is paid, with one correction after a FAIL.

    vigilance: probability that someone appeals a PASS given to bad work.
    griefing:  probability that someone appeals a PASS given to good work.
    Under v1.2 the creator always appeals a FAIL.
    """
    appeal_pass = griefing if good else vigilance
    sub = submission(seat(good, p, q, a), rules, appeal_pass, 1.0 if rules == "v1.2" else 0.0)
    return sub[P] + sub[F] * sub[P]


if __name__ == "__main__":
    q = 0.1
    for p in (0.7, 0.8, 0.9):
        print(f"\np = {p}, q = {q}: bad work is paid (%)      | good work is refused (%)")
        print("        a=0 passive  a=0 vigilant  a=0.2 passive  a=0.2 vigilant | nobody appeals  every PASS appealed")
        for rules in ("v1.1", "v1.2", "v1.3", "v1.5"):
            bad = [100 * paid(False, p, q, a, rules, v) for a in (0, 0.2) for v in (0, 1)]
            good = [100 * (1 - paid(True, p, q, 0, rules, 0, g)) for g in (0, 1)]
            print(f"{rules}  {bad[0]:10.1f} {bad[1]:13.1f} {bad[2]:14.1f} {bad[3]:15.1f} | {good[0]:10.1f} {good[1]:18.1f}")
