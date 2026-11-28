"""Closed-form results for the mechanisms compared in docs/RESEARCH.md.

Everything here assumes Judges act independently. The simulation in sim.py must reproduce
these numbers before any of its other results are used (see test_model.py).

Symbols
    p   probability that a Judge who reveals votes correctly
    q   probability that a seated Judge does not reveal (absent)
    A court rules when at least two reveals match (docs/SPEC.md rule 13); otherwise it is void.
"""
from math import ceil, comb


def court(p: float, q: float) -> tuple[float, float, float]:
    """One three-Judge court: (P correct ruling, P wrong ruling, P void)."""
    three = (1 - q) ** 3
    two = 3 * (1 - q) ** 2 * q
    correct = three * (3 * p**2 - 2 * p**3) + two * p**2
    wrong = three * (3 * (1 - p) ** 2 - 2 * (1 - p) ** 3) + two * (1 - p) ** 2
    return correct, wrong, 1 - correct - wrong


def b0(p: float, q: float) -> tuple[float, float, float]:
    """B0: a single court, no redraw. (correct, wrong, protocol failure)."""
    return court(p, q)


def b1(p: float, q: float) -> tuple[float, float, float]:
    """B1 (the v1.0 contract): one redraw after a void court."""
    c, w, v = court(p, q)
    return c * (1 + v), w * (1 + v), v * v


def a1(p: float, q: float, appeal_if_wrong: float, appeal_if_right: float) -> tuple[float, float, float]:
    """A1: B1 plus one appeal heard by a fresh B1 panel whose ruling is final.

    The losing side appeals with probability `appeal_if_wrong` when the first ruling is wrong
    and `appeal_if_right` when it is right. If the appeal panel fails to rule, the first
    ruling stands.
    """
    c, w, f = b1(p, q)
    correct = c * ((1 - appeal_if_right) + appeal_if_right * (c + f)) + w * appeal_if_wrong * c
    wrong = w * ((1 - appeal_if_wrong) + appeal_if_wrong * (w + f)) + c * appeal_if_right * w
    return correct, wrong, f


def expected_courts_b1(p: float, q: float) -> float:
    return 1 + court(p, q)[2]


def expected_courts_a1(p: float, q: float, appeal_if_wrong: float, appeal_if_right: float) -> float:
    c, w, _ = b1(p, q)
    per_instance = expected_courts_b1(p, q)
    return per_instance * (1 + c * appeal_if_right + w * appeal_if_wrong)


def capture(controlled: int, pool: int) -> float:
    """P(one party holds at least two of three seats) when it controls `controlled` of `pool`
    eligible Judges and seats are drawn uniformly without replacement."""
    if pool < 3:
        return 0.0
    ways = comb(pool, 3)
    two = comb(controlled, 2) * (pool - controlled)
    three = comb(controlled, 3)
    return (two + three) / ways


def capture_large_pool(fraction: float) -> float:
    return 3 * fraction**2 - 2 * fraction**3


def veto(
    truth_good: bool,
    backers: int,
    threshold: float,
    turnout: float,
    backer_accuracy: float,
    strategic: float,
    hostile_share: float,
) -> float:
    """V: money is released unless backers holding at least `threshold` of the funds object.

    Equal stakes. A share `hostile_share` belongs to the creator's own wallets and never
    objects. Every other backer takes part with probability `turnout`; a participant objects
    always if strategic (wants the refund regardless), otherwise when their own judgement,
    right with probability `backer_accuracy`, says the work is bad.

    Returns P(correct outcome): release when the work is good, block when it is bad.
    """
    honest = backers - round(backers * hostile_share)
    says_bad = (1 - backer_accuracy) if truth_good else backer_accuracy
    object_rate = turnout * (strategic + (1 - strategic) * says_bad)
    needed = ceil(threshold * backers)
    blocked = sum(
        comb(honest, k) * object_rate**k * (1 - object_rate) ** (honest - k)
        for k in range(needed, honest + 1)
    )
    return (1 - blocked) if truth_good else blocked
