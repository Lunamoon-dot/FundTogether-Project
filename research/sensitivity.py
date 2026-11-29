"""Do the conclusions of appeal_model and funding_model survive when the assumed inputs move?

The group cannot run an experiment with outside participants, so the inputs are swept over the
ranges measured in comparable systems (see reports/): Judge accuracy p from 0.67 to 0.89 and
absence q from 0.058 to 0.31. Each claim is checked on every point of the grid; a claim that
fails anywhere is reported with the points where it fails.

    python research/sensitivity.py
"""
import appeal_model as court
import funding_model as funding

P = [0.67 + 0.02 * i for i in range(12)]  # 0.67 .. 0.89
Q = [0.058, 0.10, 0.15, 0.20, 0.25, 0.31]
A = [0.0, 0.1, 0.2, 0.3]  # share of tickets held by an attacker who always votes PASS


def bad(p, q, a, rules, vigilance):
    return court.paid(False, p, q, a, rules, vigilance)


def refused(p, q, rules, griefing=0.0):
    return 1 - court.paid(True, p, q, 0, rules, 0, griefing)


CLAIMS = {
    "v1.3 pays less bad work than v1.1 when nobody appeals":
        lambda p, q, a: bad(p, q, a, "v1.3", 0) < bad(p, q, a, "v1.1", 0),
    "v1.2 pays more bad work than v1.1 when nobody appeals":
        lambda p, q, a: bad(p, q, a, "v1.2", 0) > bad(p, q, a, "v1.1", 0),
    "v1.3 with an appellant pays less bad work than v1.3 without":
        lambda p, q, a: bad(p, q, a, "v1.3", 1) < bad(p, q, a, "v1.3", 0),
    "v1.3 refuses more good work than v1.1 (the price)":
        lambda p, q, a: refused(p, q, "v1.3") > refused(p, q, "v1.1"),
    "v1.3 refuses less than 10% of good work":
        lambda p, q, a: refused(p, q, "v1.3") < 0.10,
    "v1.5 (reserves) refuses less good work than v1.3":
        lambda p, q, a: refused(p, q, "v1.5") < refused(p, q, "v1.3"),
    "v1.5 refuses less than 11% of good work":
        lambda p, q, a: refused(p, q, "v1.5") < 0.11,
    "v1.5 still pays less bad work than v1.1 when nobody appeals":
        lambda p, q, a: bad(p, q, a, "v1.5", 0) < bad(p, q, a, "v1.1", 0),
    "v1.5 pays more bad work than v1.3 when nobody appeals (the price of reserves)":
        lambda p, q, a: bad(p, q, a, "v1.5", 0) > bad(p, q, a, "v1.3", 0),
    "staged funding never pays more for bad work (d = 0.5, 4 milestones)":
        lambda p, q, a: funding.bad_money_paid(4, bad(p, q, a, "v1.3", 0), 0.5, "staged")
        <= funding.bad_money_paid(4, bad(p, q, a, "v1.3", 0), 0.5, "whole"),
}


def sweep():
    """Returns {claim: [points where it fails]} over the whole grid."""
    failures = {name: [] for name in CLAIMS}
    for p in P:
        for q in Q:
            for a in A:
                for name, holds in CLAIMS.items():
                    if not holds(p, q, a):
                        failures[name].append((round(p, 2), q, a))
    return failures


def break_even_rho(n, beta):
    """Share of later rounds that must fill for a good creator's expected paid milestones under
    staged funding to reach 90% of whole funding. Found by bisection."""
    target = 0.9 * funding.expected_paid(n, beta, 1.0, "whole")
    lo, hi = 0.0, 1.0
    for _ in range(50):
        mid = (lo + hi) / 2
        if funding.expected_paid(n, beta, mid, "staged") < target:
            lo = mid
        else:
            hi = mid
    return hi


if __name__ == "__main__":
    points = len(P) * len(Q) * len(A)
    print(f"Grid: {points} points (p {P[0]:.2f}-{P[-1]:.2f}, q {Q[0]}-{Q[-1]}, attacker 0-{A[-1]})\n")
    for name, failed in sweep().items():
        if not failed:
            print(f"holds everywhere   {name}")
        else:
            print(f"FAILS at {len(failed):3d}/{points}  {name}")
            print(f"                   first: {failed[0]}, last: {failed[-1]}")
    print("\nBad work paid, nobody appeals, no attacker (v1.1 / v1.2 / v1.3 / v1.5):")
    for p in (0.67, 0.78, 0.89):
        for q in (0.058, 0.31):
            row = " / ".join(f"{bad(p, q, 0, r, 0):5.1%}" for r in ("v1.1", "v1.2", "v1.3", "v1.5"))
            print(f"  p = {p}, q = {q}:  {row}    good work refused, v1.3 / v1.5: {refused(p, q, 'v1.3'):.1%} / {refused(p, q, 'v1.5'):.1%}")
    print("\nShare of later rounds that must fill for staged funding to give a good creator")
    print("90% of the milestones paid under whole funding (p = 0.8, q = 0.1):")
    beta = refused(0.8, 0.1, "v1.3")
    for n in (2, 4, 8):
        print(f"  {n} milestones: {break_even_rho(n, beta):.1%}")
