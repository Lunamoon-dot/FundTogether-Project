"""Compares the two ways a campaign can be funded (SPEC v1.4), category by category.

    whole   the whole goal is raised before any work starts; money is released by milestone
    staged  each milestone is funded in its own round, opened once the one before it is paid

A campaign has n milestones of equal budget 1, each taking one period of work. The court's
error rates per milestone come from appeal_model (v1.3 rules):

    alpha   a milestone of bad work is paid anyway
    beta    a milestone of good work is refused after both submissions

Two more inputs exist only for staged funding and are assumptions, not measurements:

    rho     a later round fills, given the work so far was good
    d       backers notice that a paid milestone was in fact bad and do not fund the next round

    python research/funding_model.py
"""
import appeal_model


def locked_capital(n, mode):
    """Budget-periods backers have locked in escrow when every milestone passes."""
    return n * (n + 1) / 2 if mode == "whole" else float(n)


def completion(n, beta, rho, mode):
    """Probability that a creator who does good work gets every milestone paid."""
    courts = (1 - beta) ** n
    return courts if mode == "whole" else courts * rho ** (n - 1)


def expected_paid(n, beta, rho, mode):
    """Expected number of milestones paid to a creator who does good work throughout."""
    step = (1 - beta) if mode == "whole" else (1 - beta) * rho
    first = 1 - beta
    return sum(first * step**i for i in range(n))


def bad_money_paid(remaining, alpha, d, mode):
    """Expected budget paid for bad work when the creator delivers bad work on each of the
    `remaining` milestones. A FAIL ends the campaign (the correction is inside alpha)."""
    carry = alpha if mode == "whole" else alpha * (1 - d)
    return sum(alpha * carry**j for j in range(remaining))


def committed_when_creator_turns_bad(remaining, mode):
    """Budget already in escrow, and so subject to court error, at the moment the creator
    starts delivering bad work with `remaining` milestones to go."""
    return float(remaining) if mode == "whole" else 1.0


if __name__ == "__main__":
    p, q, n = 0.8, 0.1, 4
    beta = 1 - appeal_model.paid(True, p, q, 0, "v1.3", 0)
    print(f"n = {n} milestones; Judges right {p:.0%} of the time, absent {q:.0%}; beta = {beta:.1%}")
    print("\nCategory                                              whole   staged")
    print(f"Capital locked, all milestones pass (budget-periods)  {locked_capital(n, 'whole'):5.1f}   {locked_capital(n, 'staged'):5.1f}")
    for rho in (0.9, 0.7):
        w, s = completion(n, beta, rho, "whole"), completion(n, beta, rho, "staged")
        print(f"Good creator is paid for everything (rho = {rho})        {w:5.1%}   {s:5.1%}")
        w, s = expected_paid(n, beta, rho, "whole"), expected_paid(n, beta, rho, "staged")
        print(f"Good creator: milestones paid on average (rho = {rho})   {w:5.2f}   {s:5.2f}")
    print(f"Budget exposed when the creator turns bad at once       {committed_when_creator_turns_bad(n, 'whole'):5.1f}   {committed_when_creator_turns_bad(n, 'staged'):5.1f}")
    for label, vigilance in (("nobody appeals", 0), ("someone appeals", 1)):
        alpha = appeal_model.paid(False, p, q, 0, "v1.3", vigilance)
        for d in (0.0, 0.5, 0.9):
            w, s = bad_money_paid(n, alpha, d, "whole"), bad_money_paid(n, alpha, d, "staged")
            print(f"Paid for bad work, {label}, d = {d} (budgets)     {w:6.4f}  {s:6.4f}")
    for a in (0.2,):
        alpha = appeal_model.paid(False, p, q, a, "v1.3", 0)
        for d in (0.0, 0.5, 0.9):
            w, s = bad_money_paid(n, alpha, d, "whole"), bad_money_paid(n, alpha, d, "staged")
            print(f"Paid for bad work, attacker 20% of tickets, d = {d}     {w:6.4f}  {s:6.4f}")
