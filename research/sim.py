"""Monte Carlo versions of the mechanisms in model.py, plus what the formulas cannot cover:
correlated Judge errors. Standard library only; every run is seeded.
"""
import random
from dataclasses import dataclass, field


@dataclass
class Tally:
    trials: int = 0
    correct: int = 0
    wrong: int = 0
    failed: int = 0
    courts: int = 0
    fees: int = 0  # Judge fees paid, in units of one Judge's fee
    extra: dict = field(default_factory=dict)

    def rate(self, name: str) -> float:
        return getattr(self, name) / self.trials


def _court(rng: random.Random, p: float, q: float, rho: float) -> tuple[str, int]:
    """One court. Returns ('C' | 'W' | 'V', number of Judges who revealed).

    With probability `rho` the three Judges share one judgement (a common error source, such
    as misleading evidence); otherwise each judges independently.
    """
    present = [rng.random() >= q for _ in range(3)]
    if rng.random() < rho:
        shared = rng.random() < p
        right = [shared] * 3
    else:
        right = [rng.random() < p for _ in range(3)]
    correct = sum(1 for i in range(3) if present[i] and right[i])
    wrong = sum(1 for i in range(3) if present[i] and not right[i])
    outcome = "C" if correct >= 2 else "W" if wrong >= 2 else "V"
    return outcome, correct + wrong


def _instance(rng, p, q, rho, redraw: bool, tally: Tally) -> str:
    """A ruling attempt: one court, plus one redraw when `redraw` and the court is void."""
    for _ in range(2 if redraw else 1):
        outcome, revealed = _court(rng, p, q, rho)
        tally.courts += 1
        if outcome != "V":
            tally.fees += revealed
            return outcome
    return "V"


def run_courts(
    mechanism: str,
    trials: int,
    seed: int,
    p: float,
    q: float,
    rho: float = 0.0,
    appeal_if_wrong: float = 0.0,
    appeal_if_right: float = 0.0,
) -> Tally:
    """mechanism: 'B0' single court, 'B1' with one redraw, 'A1' B1 plus one appeal."""
    rng = random.Random(f"{mechanism}:{seed}:{p}:{q}:{rho}:{appeal_if_wrong}:{appeal_if_right}")
    tally = Tally(trials=trials)
    appeals = 0
    for _ in range(trials):
        final = _instance(rng, p, q, rho, redraw=mechanism != "B0", tally=tally)
        if mechanism == "A1" and final != "V":
            chance = appeal_if_wrong if final == "W" else appeal_if_right
            if rng.random() < chance:
                appeals += 1
                second = _instance(rng, p, q, rho, redraw=True, tally=tally)
                if second != "V":
                    final = second
        if final == "C":
            tally.correct += 1
        elif final == "W":
            tally.wrong += 1
        else:
            tally.failed += 1
    tally.extra["appeals"] = appeals
    return tally


def run_veto(
    trials: int,
    seed: int,
    truth_good: bool,
    backers: int,
    threshold: float,
    turnout: float,
    backer_accuracy: float,
    strategic: float,
    hostile_share: float,
) -> Tally:
    """Optimistic release with a backer veto. See model.veto for the behaviour assumed."""
    rng = random.Random(
        f"V:{seed}:{truth_good}:{backers}:{threshold}:{turnout}:{backer_accuracy}:{strategic}:{hostile_share}"
    )
    tally = Tally(trials=trials)
    honest = backers - round(backers * hostile_share)
    needed = threshold * backers
    for _ in range(trials):
        objections = 0
        for _ in range(honest):
            if rng.random() >= turnout:
                continue
            if rng.random() < strategic:
                objections += 1
                continue
            judged_right = rng.random() < backer_accuracy
            thinks_good = truth_good if judged_right else not truth_good
            if not thinks_good:
                objections += 1
        blocked = objections >= needed
        if blocked != truth_good:
            tally.correct += 1
        else:
            tally.wrong += 1
    return tally


def wilson(successes: int, trials: int, z: float = 1.96) -> tuple[float, float]:
    """95% Wilson score interval for a proportion."""
    if trials == 0:
        return 0.0, 1.0
    rate = successes / trials
    denom = 1 + z * z / trials
    centre = (rate + z * z / (2 * trials)) / denom
    half = z * ((rate * (1 - rate) / trials + z * z / (4 * trials * trials)) ** 0.5) / denom
    return max(0.0, centre - half), min(1.0, centre + half)
