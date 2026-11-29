"""Does it pay to cheat? Expected profit of a creator who submits bad work, under SPEC v1.5.

The cheat may also run Judge wallets holding a share `a` of the tickets; those always vote
PASS. What the cheat can gain is the milestone budget. What the rules can take is the stake
behind PASS votes that an appeal court overturns (all of it against four or five FAIL votes,
half against three), and that only happens when someone appeals. Everything is in units of the
milestone budget. Fees earned by the cheat's own Judges and the cost of idle capital are left
out: both are small next to the budget.

Same assumptions as appeal_model: honest Judges are right with probability p, absent with
probability q, and err independently.

    python research/attack_cost.py
"""
from math import comb

RESERVES = 2
STAKE_RATE = 0.05  # stake per seat over the milestone budget (SPEC: stakeRateBps)
FEE = 0.01  # one Judge's fee over the budget


def mix(p, q, a):
    """A vote that is counted comes from the cheat, an honest PASS (wrong) or an honest FAIL.
    Returns (probability that a seat gives a vote, those three shares)."""
    present = a + (1 - a) * (1 - q)
    return present, (a / present, (1 - a) * (1 - q) * (1 - p) / present, (1 - a) * (1 - q) * p / present)


def court(n, p, q, a):
    """{(ruling, cheat's PASS votes, FAIL votes): probability} for a court of n with reserves,
    formed again once when void. Rulings: U unanimous PASS, S split PASS, F, V void twice."""
    present, (cheat, wrong, right) = mix(p, q, a)
    quorum, total = (n + 1) // 2, n + RESERVES
    once = {}
    for shows in range(total + 1):
        p_shows = comb(total, shows) * present**shows * (1 - present) ** (total - shows)
        counted = min(n, shows)
        for mine in range(counted + 1):
            for fail in range(counted - mine + 1):
                honest_pass = counted - mine - fail
                pr = (
                    p_shows * comb(counted, mine) * comb(counted - mine, fail)
                    * cheat**mine * right**fail * wrong**honest_pass
                )
                passes = mine + honest_pass
                ruling = ("U" if passes == n else "S") if passes >= quorum else "F" if fail >= quorum else "V"
                key = (ruling, mine if ruling in "US" else 0, fail if ruling == "F" else 0)
                once[key] = once.get(key, 0.0) + pr
    void = sum(pr for (ruling, _, _), pr in once.items() if ruling == "V")
    out = {key: pr * (1 + void) for key, pr in once.items() if key[0] != "V"}
    out[("V", 0, 0)] = void * void
    return out


def submission(p, q, a, vigilance):
    """(paid, failed, expected stake the cheat loses) for one submission of bad work.
    vigilance: probability that someone appeals a PASS."""
    first, more, appeal = court(3, p, q, a), court(2, p, q, a), court(5, p, q, a)
    held = {}  # the cheat's PASS votes behind a provisional PASS -> probability
    failed = 0.0
    for (ruling, mine, _), pr in first.items():
        if ruling == "U":
            held[mine] = held.get(mine, 0.0) + pr
        elif ruling == "F":
            failed += pr
        elif ruling == "S":
            for (again, extra, _), pr2 in more.items():
                if again in "US":
                    held[mine + extra] = held.get(mine + extra, 0.0) + pr * pr2
                elif again == "F":
                    failed += pr * pr2
    full = sum(pr for (ruling, _, fail), pr in appeal.items() if ruling == "F" and fail >= 4)
    half = sum(pr for (ruling, _, fail), pr in appeal.items() if ruling == "F" and fail == 3)
    provisional = sum(held.values())
    votes = sum(k * pr for k, pr in held.items())
    paid = provisional * (1 - vigilance * (full + half))
    failed += provisional * vigilance * (full + half)
    lost = votes * vigilance * (full + half / 2) * STAKE_RATE
    return paid, failed, lost


def campaign(p, q, a, vigilance):
    """(probability the bad milestone is paid, expected stake lost) over both submissions."""
    paid, failed, lost = submission(p, q, a, vigilance)
    return paid + failed * paid, lost + failed * lost


def deposit_to_deter(p, q, a, vigilance):
    """Deposit, lost when the milestone ends in FAIL, at which bad work stops paying."""
    paid, lost = campaign(p, q, a, vigilance)
    return max(0.0, (paid - lost) / (1 - paid))


if __name__ == "__main__":
    p, q = 0.8, 0.1
    print(f"Bad work, both submissions, p = {p}, q = {q}, stake {STAKE_RATE:.0%} of the budget per seat.")
    print("All amounts as a share of the milestone budget.\n")
    print("cheat's tickets  someone appeals   paid   stake lost   profit   deposit that deters")
    for a in (0.0, 0.1, 0.2, 0.3, 0.5):
        for vigilance in (0.0, 0.07, 0.5, 1.0):
            paid, lost = campaign(p, q, a, vigilance)
            print(f"{a:12.0%} {vigilance:16.0%} {paid:9.1%} {lost:10.2%} {paid - lost:9.1%} {deposit_to_deter(p, q, a, vigilance):14.1%}")
        print()
    print("Largest stake the rules can take in one case: five PASS votes, so "
          f"{5 * STAKE_RATE:.0%} of the budget; the budget itself is 100%.")
    print("\nFees a failed milestone costs the backers today (two submissions, three to five")
    print(f"Judges each): {6 * FEE:.0%} to {10 * FEE:.0%} of the budget. The creator loses nothing.")
