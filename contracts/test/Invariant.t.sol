// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Test } from "forge-std/Test.sol";
import { MockUSDC } from "../src/MockUSDC.sol";
import { CampaignEscrow } from "../src/CampaignEscrow.sol";
import { JudgeCourt } from "../src/JudgeCourt.sol";

/// Random actors doing random things. Calls that revert are simply ignored.
contract Handler is Test {
    uint256 internal constant USDC = 1e6;

    MockUSDC public usdc;
    CampaignEscrow public escrow;
    JudgeCourt public court;
    address[] public actors;

    mapping(uint256 => mapping(address => JudgeCourt.Vote)) internal _committed;

    constructor(MockUSDC usdc_, CampaignEscrow escrow_) {
        usdc = usdc_;
        escrow = escrow_;
        court = escrow_.court();
        for (uint256 i = 0; i < 18; i++) {
            address actor = makeAddr(string.concat("actor", vm.toString(i)));
            actors.push(actor);
            usdc.mint(actor, 1_000_000 * USDC);
            vm.startPrank(actor);
            usdc.approve(address(escrow), type(uint256).max);
            usdc.approve(address(court), type(uint256).max);
            if (i >= 4) court.stake(100 * USDC);
            vm.stopPrank();
        }
    }

    function actorCount() external view returns (uint256) {
        return actors.length;
    }

    /// Actors 0-3 create and back campaigns; the other fourteen only judge, enough for a first
    /// court, its extension and an appeal court on the same evidence.
    function _actor(uint256 seed) internal view returns (address) {
        return actors[seed % 4];
    }

    function _judge(uint256 seed) internal view returns (address) {
        return actors[4 + seed % (actors.length - 4)];
    }

    function _campaignId(uint256 seed) internal view returns (uint256) {
        uint256 count = escrow.campaignCount();
        return count == 0 ? 0 : 1 + seed % count;
    }

    function _caseId(uint256 seed) internal view returns (uint256) {
        uint256 count = court.caseCount();
        return count == 0 ? 0 : 1 + seed % count;
    }

    /// A case that is open for claims (seated = false) or whose court is seated (seated =
    /// true), scanning from a random start; 0 when there is none.
    function _caseIn(uint256 seed, bool seated) internal view returns (uint256) {
        uint256 count = court.caseCount();
        for (uint256 i = 0; i < count; i++) {
            uint256 caseId = 1 + (seed + i) % count;
            JudgeCourt.Case memory c = court.getCase(caseId);
            if (c.state != JudgeCourt.CaseState.OPEN) continue;
            if (seated ? court.isSeated(caseId) : block.timestamp < c.drawDeadline) return caseId;
        }
        return 0;
    }

    function create(uint256 actorSeed, uint256 count, uint256 budget, uint256 feeBps, bool staged)
        external
    {
        count = bound(count, 1, 3);
        feeBps = bound(feeBps, 10, 499);
        budget = bound(budget, 20 * USDC, 500 * USDC);
        uint256[] memory budgets = new uint256[](count);
        uint64[] memory windows = new uint64[](count);
        for (uint256 i = 0; i < count; i++) {
            budgets[i] = budget + i;
            windows[i] = 2 days;
        }
        uint256 goal = budget * count + count * (count - 1) / 2;
        vm.prank(_actor(actorSeed));
        escrow.createCampaign(
            goal,
            uint64(block.timestamp) + 5 days,
            staged ? 2 days : 0,
            feeBps,
            // Five seats when the fee rate leaves room for the 28 fees they can cost.
            feeBps < 350 && budget % 2 == 0 ? 5 : 3,
            budgets,
            windows,
            "t"
        );
    }

    function contribute(uint256 actorSeed, uint256 campaignSeed, uint256 amount, bool fill)
        external
    {
        uint256 id = _campaignId(campaignSeed);
        if (id == 0) return;
        uint256 missing = escrow.fundingGap(id);
        if (missing == 0) return;
        amount = fill ? missing : bound(amount, 1, missing);
        vm.prank(_actor(actorSeed));
        escrow.contribute(id, amount);
    }

    function submit(uint256 campaignSeed, uint256 entropy) external {
        uint256 id = _campaignId(campaignSeed);
        if (id == 0) return;
        vm.prank(escrow.getCampaign(id).creator);
        escrow.submitEvidence(id, "e");
        _seatOpenCases(entropy);
    }

    /// Most of the time, has every Judge claim a seat on every case that is still open for
    /// claims, so that runs reach commit, reveal and rulings instead of ending void.
    function _seatOpenCases(uint256 entropy) internal {
        if (entropy % 4 == 0) return;
        vm.roll(block.number + 1);
        uint256 count = court.caseCount();
        for (uint256 caseId = 1; caseId <= count; caseId++) {
            JudgeCourt.Case memory c = court.getCase(caseId);
            if (c.state != JudgeCourt.CaseState.OPEN || block.timestamp >= c.drawDeadline) {
                continue;
            }
            for (uint256 i = 4; i < actors.length; i++) {
                vm.prank(actors[i]);
                try court.claimSeat(caseId) { } catch { }
            }
        }
    }

    function stake(uint256 actorSeed, uint256 amount, bool backerToo) external {
        vm.prank(backerToo ? _actor(actorSeed) : _judge(actorSeed));
        court.stake(bound(amount, 1, 60 * USDC));
    }

    function unstake(uint256 actorSeed, uint256 amount) external {
        vm.prank(actorSeed % 8 == 0 ? _actor(actorSeed) : _judge(actorSeed));
        court.unstake(bound(amount, 1, 60 * USDC));
    }

    function claim(uint256 caseSeed, uint256 actorSeed) external {
        vm.roll(block.number + 1);
        uint256 caseId = _caseIn(caseSeed, false);
        vm.prank(actorSeed % 8 == 0 ? _actor(actorSeed) : _judge(actorSeed));
        court.claimSeat(caseId == 0 ? _caseId(caseSeed) : caseId);
    }

    function commit(uint256 caseSeed, uint256 seat, bool pass) external {
        uint256 caseId = _caseIn(caseSeed, true);
        if (caseId == 0) return;
        address judge = court.getCase(caseId).judges[seat % 9];
        JudgeCourt.Vote vote = pass ? JudgeCourt.Vote.PASS : JudgeCourt.Vote.FAIL;
        bytes32 commitment = court.hashVote(caseId, judge, vote, bytes32(caseId), keccak256("r"));
        vm.prank(judge);
        court.commit(caseId, commitment);
        _committed[caseId][judge] = vote;
    }

    /// Moves one campaign up to six stages forward, the way cooperative participants would: fund
    /// it, submit evidence, seat the court, or play the seated court out (each seat votes
    /// PASS, FAIL or stays away), apply the ruling and, half of the time, appeal a PASS. Random
    /// single steps alone rarely add up to a ruling, let alone to an appeal court that rules.
    function advance(uint256 campaignSeed, uint256 votes, uint256 stages) external {
        uint256 id = _campaignId(campaignSeed);
        if (id == 0) return;
        stages = bound(stages, 1, 6);
        for (uint256 i = 0; i < stages; i++) {
            _advance(id, uint256(keccak256(abi.encode(votes, i))));
        }
    }

    function _advance(uint256 id, uint256 votes) internal {
        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        if (c.state == CampaignEscrow.CampaignState.FUNDING) {
            vm.prank(_actor(votes));
            escrow.contribute(id, escrow.fundingGap(id));
            return;
        }
        if (c.state != CampaignEscrow.CampaignState.ACTIVE) return;
        CampaignEscrow.Milestone memory m = escrow.getMilestones(id)[c.current];
        if (m.state == CampaignEscrow.MilestoneState.AWAITING) {
            vm.prank(c.creator);
            escrow.submitEvidence(id, "e");
            _seatOpenCases(1);
        } else if (m.state == CampaignEscrow.MilestoneState.APPEALABLE) {
            if (_tryAppeal(id)) _seatOpenCases(1);
        } else if (!court.isSeated(m.caseId)) {
            _seatOpenCases(1);
            vm.warp(court.getCase(m.caseId).drawDeadline);
        } else {
            _playCourt(m.caseId, votes);
            try escrow.settle(id) {
                if (votes % 2 == 0 && _tryAppeal(id)) _seatOpenCases(1);
            } catch { }
        }
    }

    function _playCourt(uint256 caseId, uint256 votes) internal {
        JudgeCourt.Case memory c = court.getCase(caseId);
        if (block.timestamp < c.commitDeadline) {
            for (uint256 seat = 0; seat < c.seats; seat++) {
                uint256 choice = (votes >> (2 * seat)) % 4; // 0 stays away; 1, 2 PASS; 3 FAIL
                address judge = c.judges[seat];
                if (choice == 0 || c.commitments[seat] != bytes32(0)) continue;
                JudgeCourt.Vote vote = choice == 3 ? JudgeCourt.Vote.FAIL : JudgeCourt.Vote.PASS;
                bytes32 commitment =
                    court.hashVote(caseId, judge, vote, bytes32(caseId), keccak256("r"));
                vm.prank(judge);
                court.commit(caseId, commitment);
                _committed[caseId][judge] = vote;
            }
            vm.warp(c.commitDeadline);
        }
        c = court.getCase(caseId);
        if (block.timestamp < c.revealDeadline) {
            for (uint256 seat = 0; seat < c.seats; seat++) {
                if (c.commitments[seat] == bytes32(0) || c.votes[seat] != JudgeCourt.Vote.NONE) {
                    continue;
                }
                if ((votes >> (20 + seat)) % 8 == 0) continue; // commits, then withholds
                vm.prank(c.judges[seat]);
                court.reveal(caseId, _committed[caseId][c.judges[seat]], bytes32(caseId), "r");
            }
            vm.warp(c.revealDeadline);
        }
    }

    function reveal(uint256 caseSeed, uint256 seat) external {
        uint256 caseId = _caseIn(caseSeed, true);
        if (caseId == 0) return;
        address judge = court.getCase(caseId).judges[seat % 9];
        vm.prank(judge);
        court.reveal(caseId, _committed[caseId][judge], bytes32(caseId), "r");
    }

    function warp(uint256 secs) external {
        vm.warp(block.timestamp + bound(secs, 1 hours, 2 days));
    }

    function settle(uint256 campaignSeed) external {
        uint256 count = escrow.campaignCount();
        for (uint256 i = 0; i < count; i++) {
            uint256 id = 1 + (campaignSeed + i) % count;
            try escrow.settle(id) {
                if (campaignSeed % 3 == 0) _tryAppeal(id);
                _seatOpenCases(campaignSeed);
                return;
            } catch { }
        }
    }

    /// The first actor able to post the bond appeals.
    function _tryAppeal(uint256 id) internal returns (bool) {
        for (uint256 i = 0; i < actors.length; i++) {
            vm.prank(actors[i]);
            try escrow.appeal(id) {
                return true;
            } catch { }
        }
        return false;
    }

    function appeal(uint256 campaignSeed, uint256 entropy) external {
        uint256 count = escrow.campaignCount();
        for (uint256 i = 0; i < count; i++) {
            if (_tryAppeal(1 + (campaignSeed + i) % count)) {
                _seatOpenCases(entropy);
                return;
            }
        }
    }

    function withdrawBond(uint256 actorSeed) external {
        for (uint256 i = 0; i < actors.length; i++) {
            address actor = actors[(actorSeed + i) % actors.length];
            if (escrow.bondCredit(actor) == 0) continue;
            vm.prank(actor);
            escrow.withdrawBond();
            return;
        }
    }

    function claimRefund(uint256 actorSeed, uint256 campaignSeed) external {
        uint256 id = _campaignId(campaignSeed);
        for (uint256 i = 0; i < 4; i++) {
            address backer = _actor(actorSeed + i);
            if (
                escrow.roundContributionOf(id, escrow.roundOf(id), backer) > 0
                    && !escrow.refundClaimed(id, backer)
            ) {
                vm.prank(backer);
                escrow.claimRefund(id);
                return;
            }
        }
    }

    function withdrawCreator(uint256 campaignSeed) external {
        uint256 id = _campaignId(campaignSeed);
        if (id == 0) return;
        vm.prank(escrow.getCampaign(id).creator);
        escrow.withdrawCreator(id);
    }

    function withdrawJudge(uint256 actorSeed) external {
        for (uint256 i = 0; i < actors.length; i++) {
            address judge = actors[(actorSeed + i) % actors.length];
            if (court.balanceOf(judge) > 0) {
                vm.prank(judge);
                court.withdraw();
                return;
            }
        }
    }
}

/// docs/SPEC.md rules 19 and 21.
contract InvariantTest is Test {
    uint256 internal constant USDC = 1e6;

    MockUSDC internal usdc;
    CampaignEscrow internal escrow;
    JudgeCourt internal court;
    Handler internal handler;

    function setUp() public {
        usdc = new MockUSDC();
        escrow = new CampaignEscrow(
            usdc, USDC, 3 days, 1 days, 1000, 20 * USDC + 1, 500, 0, 1 days, 1 days, 1 days
        );
        court = escrow.court();
        handler = new Handler(usdc, escrow);
        targetContract(address(handler));
    }

    /// Rule 19: the escrow holds exactly what it still owes.
    function invariant_escrowConservation() public view {
        uint256 owed;
        uint256 count = escrow.campaignCount();
        for (uint256 id = 1; id <= count; id++) {
            CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
            uint256 forfeited;
            assertLe(c.creatorWithdrawn, c.creatorCredited);
            assertLe(c.raised, c.goal);
            if (c.state == CampaignEscrow.CampaignState.REFUNDING) {
                assertLe(c.refunded, c.refundPool);
                // A forfeited creator deposit joins the pool: at most 10% of one milestone.
                forfeited = c.refundPool - (c.raised - c.creatorCredited - c.judgePaid);
                assertLe(forfeited, escrow.getMilestones(id)[c.current].budget / 10);
            }
            owed += c.raised + forfeited - c.creatorWithdrawn - c.judgePaid - c.refunded;
        }
        uint256 credits;
        uint256 actors = handler.actorCount();
        for (uint256 i = 0; i < actors; i++) {
            credits += escrow.bondCredit(handler.actors(i));
        }
        assertLe(credits, escrow.bondsHeld());
        assertEq(usdc.balanceOf(address(escrow)), owed + escrow.bondsHeld() + escrow.depositsHeld());
    }

    /// Rule 19: the creator is credited only for PAID milestones, never above their budgets,
    /// and each milestone's payout plus fees equals its budget.
    function invariant_creatorPaidOnlyForPassedMilestones() public view {
        uint256 count = escrow.campaignCount();
        for (uint256 id = 1; id <= count; id++) {
            CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
            CampaignEscrow.Milestone[] memory ms = escrow.getMilestones(id);
            uint256 paidBudgets;
            uint256 paidFees;
            uint256 allFees;
            for (uint256 i = 0; i < ms.length; i++) {
                allFees += ms[i].fees;
                assertLe(ms[i].fees, escrow.maxFees(c.courtSize) * ms[i].fee);
                assertLt(ms[i].fees, ms[i].budget);
                if (ms[i].state == CampaignEscrow.MilestoneState.PAID) {
                    paidBudgets += ms[i].budget;
                    paidFees += ms[i].fees;
                }
            }
            assertEq(c.creatorCredited, paidBudgets - paidFees);
            assertEq(c.judgePaid, allFees);
            if (c.state == CampaignEscrow.CampaignState.COMPLETED) {
                assertEq(c.creatorCredited + c.judgePaid, c.raised);
            }
        }
    }

    /// Rule 19: the court holds exactly stakes, withdrawable balances and locked remainders.
    /// A held seat and every PASS vote still open to appeal are backed by stake.
    function invariant_courtConservation() public view {
        assertEq(
            usdc.balanceOf(address(court)),
            court.stakesHeld() + court.totalBalances() + court.sunk()
        );
        uint256 stakes;
        uint256 stakers;
        uint256 balances;
        uint256 actors = handler.actorCount();
        for (uint256 i = 0; i < actors; i++) {
            address actor = handler.actors(i);
            balances += court.balanceOf(actor);
            stakes += court.stakeOf(actor);
            if (court.stakeOf(actor) > 0) stakers++;
            uint256 seat = court.seatedCase(actor);
            uint256 needed = court.lockedOf(actor);
            if (seat != 0) needed += court.getCase(seat).requiredStake;
            assertGe(court.stakeOf(actor), needed);
        }
        assertEq(court.stakesHeld(), stakes);
        assertEq(court.judgeCount(), stakers);
        assertEq(court.totalBalances(), balances);
    }

    /// Rule 21: with nobody cooperating, deadlines alone bring every campaign to an end, and
    /// then every backer can take their refund and no Judge's stake is still held.
    function invariant_everyCampaignCanEnd() public {
        uint256 snapshot = vm.snapshotState();
        uint256 count = escrow.campaignCount();
        for (uint256 step = 0; step < 12; step++) {
            vm.warp(block.timestamp + 10 days);
            for (uint256 id = 1; id <= count; id++) {
                try escrow.settle(id) { } catch { }
            }
        }
        uint256 actors = handler.actorCount();
        for (uint256 i = 0; i < actors; i++) {
            assertEq(court.lockedOf(handler.actors(i)), 0); // no stake stays held for ever
        }
        for (uint256 id = 1; id <= count; id++) {
            CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
            assertTrue(
                c.state == CampaignEscrow.CampaignState.COMPLETED
                    || c.state == CampaignEscrow.CampaignState.REFUNDING
            );
            if (c.state == CampaignEscrow.CampaignState.REFUNDING) {
                for (uint256 i = 0; i < actors; i++) {
                    address actor = handler.actors(i);
                    if (
                        escrow.roundContributionOf(id, escrow.roundOf(id), actor) > 0
                            && !escrow.refundClaimed(id, actor)
                    ) {
                        vm.prank(actor);
                        escrow.claimRefund(id);
                    }
                }
            }
        }
        vm.revertToState(snapshot);
    }
}
