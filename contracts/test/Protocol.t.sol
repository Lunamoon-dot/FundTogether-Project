// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Base } from "./Base.t.sol";
import { CampaignEscrow } from "../src/CampaignEscrow.sol";
import { JudgeCourt } from "../src/JudgeCourt.sol";

/// One test per rule of docs/SPEC.md section 4. The rule number is in each test's comment.
contract ProtocolTest is Base {
    // ------------------------------------------------------------ 4.1 funding

    /// Rule 1.
    function test_create_rejectsInvalidTerms() public {
        uint256[] memory budgets = new uint256[](1);
        uint64[] memory windows = new uint64[](1);
        windows[0] = DAY;
        uint64 deadline = uint64(block.timestamp) + DAY;

        budgets[0] = 100 * USDC;
        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // budgets do not add up to goal
        escrow.createCampaign(99 * USDC, deadline, 0, RATE, 3, budgets, windows, "t");

        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // twenty fees would eat the budget
        escrow.createCampaign(100 * USDC, deadline, 0, 500, 3, budgets, windows, "t");

        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // Judges must be paid
        escrow.createCampaign(100 * USDC, deadline, 0, 0, 3, budgets, windows, "t");

        budgets[0] = 100 * USDC;
        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // deadline in the past
        escrow.createCampaign(
            100 * USDC, uint64(block.timestamp), 0, RATE, 3, budgets, windows, "t"
        );

        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // empty terms
        escrow.createCampaign(100 * USDC, deadline, 0, RATE, 3, budgets, windows, "");

        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // nine milestones
        escrow.createCampaign(
            100 * USDC, deadline, 0, RATE, 3, new uint256[](9), new uint64[](9), "t"
        );
    }

    /// Rule 2.
    function test_contribute_limits() public {
        uint256 id = _create();
        vm.startPrank(alice);
        vm.expectRevert(CampaignEscrow.ContributionTooSmall.selector);
        escrow.contribute(id, USDC - 1);
        vm.expectRevert(CampaignEscrow.GoalExceeded.selector);
        escrow.contribute(id, 1000 * USDC + 1);

        escrow.contribute(id, 1000 * USDC - 1);
        escrow.contribute(id, 1); // the exact remainder is accepted even below the minimum
        vm.stopPrank();
        assertEq(uint8(_state(id)), uint8(CampaignEscrow.CampaignState.ACTIVE));
    }

    /// Rule 3: reaching the goal pays nobody.
    function test_funded_paysNobody() public {
        uint256 id = _createFunded();
        assertEq(usdc.balanceOf(address(escrow)), 1000 * USDC);
        assertEq(escrow.getCampaign(id).creatorCredited, 0);
        vm.prank(creator);
        vm.expectRevert(CampaignEscrow.NothingToClaim.selector);
        escrow.withdrawCreator(id);
    }

    /// Rule 4.
    function test_fundingFails_fullRefund() public {
        uint256 id = _create();
        vm.prank(alice);
        escrow.contribute(id, 700 * USDC);

        vm.expectRevert(CampaignEscrow.NothingToSettle.selector);
        _settle(id);

        vm.warp(block.timestamp + 30 * DAY);
        vm.prank(bob);
        vm.expectRevert(CampaignEscrow.FundingClosed.selector);
        escrow.contribute(id, 300 * USDC);

        _settle(id);
        assertEq(
            uint8(escrow.getCampaign(id).endReason), uint8(CampaignEscrow.EndReason.FUNDING_FAILED)
        );

        uint256 before = usdc.balanceOf(alice);
        vm.startPrank(alice);
        escrow.claimRefund(id);
        assertEq(usdc.balanceOf(alice) - before, 700 * USDC);
        vm.expectRevert(CampaignEscrow.NothingToClaim.selector); // only once
        escrow.claimRefund(id);
        vm.stopPrank();

        vm.prank(bob);
        vm.expectRevert(CampaignEscrow.NothingToClaim.selector); // never contributed
        escrow.claimRefund(id);
    }

    // ------------------------------------------------ 4.1b funding by milestone

    /// Rules 4a, 4b: each milestone is funded in its own round, opened when the one before it
    /// has been paid.
    function test_staged_fundsOneMilestoneAtATime() public {
        uint256 id = _createStaged();
        assertEq(escrow.fundingGap(id), 600 * USDC);
        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.GoalExceeded.selector); // only the first milestone is open
        escrow.contribute(id, 601 * USDC);
        vm.prank(alice);
        escrow.contribute(id, 600 * USDC);
        assertEq(uint8(_state(id)), uint8(CampaignEscrow.CampaignState.ACTIVE));
        assertEq(escrow.fundingGap(id), 0);
        vm.prank(bob);
        vm.expectRevert(CampaignEscrow.WrongState.selector); // the next round is not open yet
        escrow.contribute(id, 400 * USDC);

        _runCourt(_submit(id), _allPass());
        _settle(id);
        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.state), uint8(CampaignEscrow.CampaignState.FUNDING));
        assertEq(c.current, 1);
        assertEq(c.fundingDeadline, block.timestamp + 5 * DAY);
        assertEq(c.creatorCredited, 600 * USDC - 3 * FEE); // paid before the next round fills
        assertEq(escrow.roundOf(id), 1);
        assertEq(escrow.fundingGap(id), 400 * USDC);
        vm.prank(creator);
        vm.expectRevert(CampaignEscrow.WrongState.selector); // no work before the money is there
        escrow.submitEvidence(id, "early");

        vm.prank(bob);
        escrow.contribute(id, 400 * USDC);
        assertEq(uint8(_state(id)), uint8(CampaignEscrow.CampaignState.ACTIVE));
        assertEq(_milestone(id).deadline, block.timestamp + 7 * DAY);
        _runCourt(_submit(id), _allPass());
        _settle(id);
        assertEq(uint8(_state(id)), uint8(CampaignEscrow.CampaignState.COMPLETED));
        vm.prank(creator);
        escrow.withdrawCreator(id);
        assertEq(usdc.balanceOf(address(escrow)), 0);
    }

    /// Rule 4c: a later round that does not fill ends the campaign; only that round's money
    /// goes back, in full.
    function test_staged_unfilledRound_refundsOnlyThatRound() public {
        uint256 id = _createStaged();
        vm.prank(alice);
        escrow.contribute(id, 600 * USDC);
        _runCourt(_submit(id), _allPass());
        _settle(id);
        vm.prank(bob);
        escrow.contribute(id, 100 * USDC);

        vm.expectRevert(CampaignEscrow.NothingToSettle.selector);
        escrow.settle(id);
        vm.warp(block.timestamp + 5 * DAY);
        escrow.settle(id);
        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.FUNDING_FAILED));
        assertEq(c.refundPool, 100 * USDC);

        vm.prank(alice); // her money paid for the milestone that passed
        vm.expectRevert(CampaignEscrow.NothingToClaim.selector);
        escrow.claimRefund(id);
        uint256 before = usdc.balanceOf(bob);
        vm.prank(bob);
        escrow.claimRefund(id);
        assertEq(usdc.balanceOf(bob) - before, 100 * USDC);
        vm.prank(creator);
        escrow.withdrawCreator(id);
        assertEq(usdc.balanceOf(address(escrow)), 0);
    }

    /// Rules 4c, 17: a milestone that fails is borne by the backers of its own round.
    function test_staged_failedMilestone_refundsItsRound() public {
        uint256 id = _createStaged();
        vm.prank(alice);
        escrow.contribute(id, 600 * USDC);
        _runCourt(_submit(id), _allPass());
        _settle(id);
        vm.prank(bob);
        escrow.contribute(id, 300 * USDC);
        vm.prank(alice);
        escrow.contribute(id, 100 * USDC);
        // A backer of an earlier round is a backer of the campaign: no seat on its courts.
        assertTrue(escrow.isConflicted(id, alice));

        _runCourt(_submit(id), _allFail());
        _settle(id);
        _runCourt(_submit(id), _allFail());
        _settle(id);
        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.VERDICT_FAIL));
        assertEq(c.refundPool, 400 * USDC - 6 * FEE2);

        uint256 before = usdc.balanceOf(bob);
        vm.prank(bob);
        escrow.claimRefund(id);
        assertEq(usdc.balanceOf(bob) - before, 300 * (400 * USDC - 6 * FEE2) / 400);
        before = usdc.balanceOf(alice);
        vm.prank(alice);
        escrow.claimRefund(id);
        assertEq(usdc.balanceOf(alice) - before, 100 * (400 * USDC - 6 * FEE2) / 400);
        vm.prank(creator);
        escrow.withdrawCreator(id);
        assertEq(usdc.balanceOf(address(escrow)), 0);
    }

    /// Rule 4a: a round takes exactly the budget of its own milestone, not what is left of the goal.
    function test_staged_roundTakesOnlyItsMilestone() public {
        uint256[] memory budgets = new uint256[](3);
        budgets[0] = 100 * USDC;
        budgets[1] = 200 * USDC;
        budgets[2] = 300 * USDC;
        uint64[] memory windows = new uint64[](3);
        windows[0] = windows[1] = windows[2] = 7 * DAY;
        vm.prank(creator);
        uint256 id = escrow.createCampaign(
            600 * USDC, uint64(block.timestamp) + DAY, 5 * DAY, RATE, 3, budgets, windows, "t"
        );
        vm.prank(alice);
        escrow.contribute(id, 100 * USDC);
        _runCourt(_submit(id), _allPass());
        _settle(id);

        assertEq(escrow.fundingGap(id), 200 * USDC);
        vm.startPrank(bob);
        vm.expectRevert(CampaignEscrow.GoalExceeded.selector);
        escrow.contribute(id, 200 * USDC + 1);
        escrow.contribute(id, 200 * USDC);
        vm.stopPrank();
        assertEq(uint8(_state(id)), uint8(CampaignEscrow.CampaignState.ACTIVE));
        assertEq(escrow.getCampaign(id).roundRaised, 200 * USDC);
    }

    /// Rule 4: the first round of a campaign funded by milestone fails like any funding round.
    function test_staged_firstRoundFails_fullRefund() public {
        uint256 id = _createStaged();
        vm.prank(alice);
        escrow.contribute(id, 500 * USDC);
        vm.warp(block.timestamp + 30 * DAY);
        escrow.settle(id);
        uint256 before = usdc.balanceOf(alice);
        vm.prank(alice);
        escrow.claimRefund(id);
        assertEq(usdc.balanceOf(alice) - before, 500 * USDC);
    }

    // --------------------------------------------------------- 4.2 milestones

    /// Rules 5, 6: the whole happy path.
    function test_happyPath_completes() public {
        uint256 id = _createFunded();

        _runCourt(_submit(id), _allPass());
        _settle(id);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 3 * FEE);
        assertEq(escrow.getCampaign(id).current, 1);

        _runCourt(_submit(id), _allPass());
        _settle(id);
        assertEq(uint8(_state(id)), uint8(CampaignEscrow.CampaignState.COMPLETED));

        uint256 before = usdc.balanceOf(creator);
        vm.prank(creator);
        escrow.withdrawCreator(id);
        assertEq(usdc.balanceOf(creator) - before, 1000 * USDC - 3 * FEE - 3 * FEE2);
        assertEq(usdc.balanceOf(address(escrow)), 0);
        assertEq(court.totalBalances(), 3 * FEE + 3 * FEE2);
    }

    /// Rule 5.
    function test_missedSubmission_refundsEverything() public {
        uint256 id = _createFunded();
        vm.warp(block.timestamp + 7 * DAY);
        vm.prank(creator);
        vm.expectRevert(CampaignEscrow.SubmissionClosed.selector);
        escrow.submitEvidence(id, "late");

        _settle(id);
        assertEq(
            uint8(escrow.getCampaign(id).endReason),
            uint8(CampaignEscrow.EndReason.SUBMISSION_MISSED)
        );
        assertEq(escrow.getCampaign(id).refundPool, 1000 * USDC);
    }

    /// Rule 17: a paid milestone is not reversed when a later one ends the campaign.
    function test_laterFailure_keepsEarlierPayout() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allPass());
        _settle(id);

        vm.warp(block.timestamp + 7 * DAY);
        _settle(id);
        assertEq(escrow.getCampaign(id).refundPool, 400 * USDC);

        vm.prank(alice);
        escrow.claimRefund(id);
        vm.prank(bob);
        escrow.claimRefund(id);
        vm.prank(creator);
        escrow.withdrawCreator(id);
        assertEq(usdc.balanceOf(address(escrow)), 0);
    }

    /// Rule 7: one correction; the creator bears both courts' fees.
    function test_failThenCorrectionPasses() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(_submit(id), _allFail());
        _settle(id);

        CampaignEscrow.Milestone memory m = escrow.getMilestones(id)[0];
        assertEq(uint8(m.state), uint8(CampaignEscrow.MilestoneState.AWAITING));
        assertEq(m.deadline, block.timestamp + 3 * DAY);
        assertEq(court.seatedCase(first[0]), 0); // Judges who revealed are free again

        _runCourt(_submit(id), _allPass());
        _settle(id);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 6 * FEE);
    }

    /// Rule 7, 17: second FAIL ends the campaign; backers bear the fees pro rata.
    function test_failTwice_refundsMinusFees() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allFail());
        _settle(id);
        _runCourt(
            _submit(id), _votes(JudgeCourt.Vote.FAIL, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL)
        );
        _settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.VERDICT_FAIL));
        assertEq(c.refundPool, 1000 * USDC - 6 * FEE);

        uint256 before = usdc.balanceOf(alice);
        vm.prank(alice);
        escrow.claimRefund(id);
        assertEq(usdc.balanceOf(alice) - before, 700 * (1000 * USDC - 6 * FEE) / 1000);

        vm.prank(creator);
        vm.expectRevert(CampaignEscrow.WrongState.selector); // no third submission
        escrow.submitEvidence(id, "again");
    }

    /// Rule 8: a void court is redrawn once with different Judges.
    function test_voidCourt_redrawnOnce_thenPasses() public {
        uint256 id = _createFunded();
        uint256 firstCase = _submit(id);
        address[3] memory first = _runCourt(
            firstCase, _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL, JudgeCourt.Vote.NONE)
        );
        _settle(id);

        uint256 secondCase = _caseOf(id);
        assertTrue(secondCase != firstCase);
        assertEq(escrow.getCampaign(id).judgePaid, 0); // a void court earns no fee
        assertEq(court.balanceOf(first[0]), BOND / 2); // present Judges share the forfeited bond
        assertEq(court.balanceOf(first[1]), BOND / 2);
        assertEq(court.stakeOf(first[2]), STAKE - BOND);

        address[3] memory second = _runCourt(secondCase, _allPass());
        for (uint256 i = 0; i < 3; i++) {
            for (uint256 j = 0; j < 3; j++) {
                assertTrue(second[i] != first[j]);
            }
        }
        _settle(id);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 3 * FEE);
    }

    /// Rule 8: a second void court ends the campaign as a protocol failure.
    function test_voidTwice_protocolFail_fullRefund() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _nobody());
        _settle(id);
        _runCourt(_caseOf(id), _nobody());
        _settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.PROTOCOL_FAIL));
        assertEq(c.refundPool, 1000 * USDC);
        assertEq(court.sunk(), 6 * BOND); // rule 15: nobody revealed, the stakes are locked
        assertEq(court.stakesHeld(), judges.length * STAKE - 6 * BOND);
    }

    /// Rules 10, 8: without Judges no court forms; the claim deadline is an exit.
    function test_noJudges_drawTimesOutTwice() public {
        for (uint256 i = 0; i < judges.length; i++) {
            vm.prank(judges[i]);
            court.unstake(STAKE);
        }
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        vm.roll(block.number + 1);
        vm.prank(judges[0]);
        vm.expectRevert(JudgeCourt.StakeTooLow.selector);
        court.claimSeat(caseId);
        vm.expectRevert(CampaignEscrow.NothingToSettle.selector);
        _settle(id);

        vm.warp(block.timestamp + DAY);
        vm.prank(judges[0]);
        vm.expectRevert(JudgeCourt.DrawClosed.selector);
        court.claimSeat(caseId);
        _settle(id);
        vm.warp(block.timestamp + DAY);
        _settle(id);
        assertEq(
            uint8(escrow.getCampaign(id).endReason), uint8(CampaignEscrow.EndReason.PROTOCOL_FAIL)
        );
    }

    // -------------------------------------------------------------- 4.3 court

    /// Rule 9: stake goes in and out freely while no seat is held.
    function test_stake_andUnstake() public {
        address judge = judges[0];
        vm.startPrank(judge);
        vm.expectRevert(JudgeCourt.ZeroAmount.selector);
        court.stake(0);
        uint256 before = usdc.balanceOf(judge);
        court.unstake(STAKE);
        assertEq(usdc.balanceOf(judge) - before, STAKE);
        assertEq(court.judgeCount(), judges.length - 1);
        vm.expectRevert(JudgeCourt.InsufficientStake.selector);
        court.unstake(1);
        vm.stopPrank();
    }

    /// Rule 9: a seat locks the stake and excludes other seats.
    function test_seatedJudge_cannotUnstake() public {
        uint256 id = _createFunded();
        address[3] memory seated = _draw(_submit(id));
        vm.prank(seated[0]);
        vm.expectRevert(JudgeCourt.StakeLocked.selector);
        court.unstake(1);
    }

    /// Rule 9a: the stake a case needs follows the value it decides.
    function test_requiredStake_followsMilestoneValue() public {
        assertEq(court.requiredStakeFor(600 * USDC), 30 * USDC);
        assertEq(court.requiredStakeFor(400 * USDC), 20 * USDC);
        assertEq(court.requiredStakeFor(100 * USDC), 20 * USDC); // the floor
        assertEq(court.requiredStakeFor(600 * USDC + 1), 30 * USDC + 1); // rounds up

        vm.startPrank(judges[0]);
        court.unstake(STAKE - 25 * USDC);
        vm.stopPrank();
        uint256 caseId = _submit(_createFunded());
        assertEq(court.getCase(caseId).requiredStake, 30 * USDC);
        vm.roll(block.number + 1);
        vm.prank(judges[0]);
        vm.expectRevert(JudgeCourt.StakeTooLow.selector); // 25 is enough for the floor only
        court.claimSeat(caseId);
    }

    /// Rule 9b: stake added once a case is open, or too recently before it, does not count.
    function test_recentStake_isNotEligible() public {
        address late = makeAddr("late");
        _fundAccount(late);
        vm.prank(late);
        court.stake(STAKE);
        vm.warp(block.timestamp + DAY - 1); // one second short of mature
        uint256 caseId = _submit(_createFunded());
        vm.roll(block.number + 1);
        vm.warp(block.timestamp + 2);
        vm.prank(late);
        vm.expectRevert(JudgeCourt.StakeTooRecent.selector);
        court.claimSeat(caseId);

        vm.startPrank(judges[0]); // topping up restarts the clock
        court.stake(1);
        vm.expectRevert(JudgeCourt.StakeTooRecent.selector);
        court.claimSeat(caseId);
        vm.stopPrank();
    }

    /// Rule 10: the creator and backers cannot sit on their own campaign.
    function test_claim_excludesCreatorAndBackers() public {
        address[3] memory conflicted = [creator, alice, bob];
        for (uint256 i = 0; i < 3; i++) {
            vm.prank(conflicted[i]);
            court.stake(STAKE);
        }
        vm.warp(block.timestamp + DAY + 1);
        uint256 caseId = _submit(_createFunded());
        vm.roll(block.number + 1);
        for (uint256 i = 0; i < 3; i++) {
            vm.prank(conflicted[i]);
            vm.expectRevert(JudgeCourt.Conflicted.selector);
            court.claimSeat(caseId);
        }
    }

    /// Rule 10: the three lowest tickets sit, whatever the order of the claims.
    function test_lowestTicketsSit_whateverTheClaimOrder() public {
        uint256 caseId = _submit(_createFunded());
        vm.expectRevert(JudgeCourt.SeedUnavailable.selector); // not before the next block
        court.fixSeed(caseId);
        vm.roll(block.number + 1);
        court.fixSeed(caseId);

        // Sort the Judges by ticket, best first.
        address[] memory order = new address[](judges.length);
        for (uint256 i = 0; i < judges.length; i++) {
            order[i] = judges[i];
        }
        for (uint256 i = 0; i < order.length; i++) {
            for (uint256 j = i + 1; j < order.length; j++) {
                if (court.ticketOf(caseId, order[j]) < court.ticketOf(caseId, order[i])) {
                    (order[i], order[j]) = (order[j], order[i]);
                }
            }
        }
        // Claim worst first: every better ticket pushes the worst seat out.
        for (uint256 i = order.length; i > 0; i--) {
            vm.prank(order[i - 1]);
            court.claimSeat(caseId);
        }
        vm.prank(order[5]);
        vm.expectRevert(JudgeCourt.TicketTooHigh.selector);
        court.claimSeat(caseId);

        // Three seats and two reserves, in ticket order.
        JudgeCourt.Case memory c = court.getCase(caseId);
        assertEq(c.seats, 5);
        for (uint256 i = 0; i < 5; i++) {
            assertEq(c.judges[i], order[i]);
            assertEq(court.seatedCase(order[i]), caseId);
            assertEq(court.seatedCase(order[i + 5]), 0); // displaced Judges are free again
        }
        vm.prank(order[0]);
        vm.expectRevert(JudgeCourt.CourtNotSeated.selector); // voting waits for the deadline
        court.commit(caseId, bytes32(uint256(1)));
    }

    /// Rule 10: a seed that was never fixed in time seats nobody.
    function test_seedExpires_caseEndsVoid() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        vm.roll(block.number + 300); // past what the EVM remembers, no history contract here
        vm.prank(judges[0]);
        vm.expectRevert(JudgeCourt.SeedUnavailable.selector);
        court.claimSeat(caseId);
        vm.warp(court.getCase(caseId).drawDeadline);
        _settle(id);
        assertEq(uint8(court.getCase(caseId).outcome), uint8(JudgeCourt.Outcome.VOID));
    }

    /// Rule 10: fewer than three claims is a void court, and nobody is penalised.
    function test_tooFewClaims_voidsWithoutPenalty() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        vm.roll(block.number + 1);
        for (uint256 i = 0; i < 2; i++) {
            vm.prank(judges[i]);
            court.claimSeat(caseId);
        }
        vm.warp(court.getCase(caseId).drawDeadline);
        vm.prank(judges[0]);
        vm.expectRevert(JudgeCourt.CourtNotSeated.selector);
        court.commit(caseId, bytes32(uint256(1)));
        _settle(id);

        assertEq(uint8(court.getCase(caseId).outcome), uint8(JudgeCourt.Outcome.VOID));
        assertEq(court.seatedCase(judges[0]), 0);
        assertEq(court.stakeOf(judges[0]), STAKE);
        assertEq(court.sunk(), 0);
    }

    /// Rules 11, 12.
    function test_commitReveal_rules() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[3] memory seated = _draw(caseId);
        JudgeCourt.Vote pass = JudgeCourt.Vote.PASS;

        vm.prank(alice);
        vm.expectRevert(JudgeCourt.NotSeated.selector);
        court.commit(caseId, bytes32(uint256(1)));

        _commit(caseId, seated[0], pass);
        vm.prank(seated[0]);
        vm.expectRevert(JudgeCourt.AlreadyCommitted.selector);
        court.commit(caseId, bytes32(uint256(1)));

        vm.prank(seated[0]);
        vm.expectRevert(JudgeCourt.RevealNotOpen.selector); // others have not committed yet
        court.reveal(caseId, pass, _salt(seated[0]), "reason");

        // A Judge who copies another's commitment cannot reveal it: the hash binds the Judge.
        bytes32 copied =
            court.hashVote(caseId, seated[0], pass, _salt(seated[0]), keccak256("reason"));
        vm.prank(seated[1]);
        court.commit(caseId, copied);
        _commit(caseId, seated[2], pass);
        vm.warp(court.getCase(caseId).commitDeadline); // reserves stayed silent

        vm.prank(seated[1]);
        vm.expectRevert(JudgeCourt.CommitmentMismatch.selector);
        court.reveal(caseId, pass, _salt(seated[0]), "reason");

        vm.prank(seated[0]);
        vm.expectRevert(JudgeCourt.CommitmentMismatch.selector); // a different vote
        court.reveal(caseId, JudgeCourt.Vote.FAIL, _salt(seated[0]), "reason");

        _reveal(caseId, seated[0], pass);
        vm.prank(seated[0]);
        vm.expectRevert(JudgeCourt.AlreadyRevealed.selector);
        court.reveal(caseId, pass, _salt(seated[0]), "reason");

        vm.warp(court.getCase(caseId).revealDeadline);
        vm.prank(seated[2]);
        vm.expectRevert(JudgeCourt.RevealClosed.selector);
        court.reveal(caseId, pass, _salt(seated[2]), "reason");
    }

    /// Rule 12: commits close at the deadline.
    function test_commit_closesAtDeadline() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[3] memory seated = _draw(caseId);
        vm.warp(court.getCase(caseId).commitDeadline);
        vm.prank(seated[0]);
        vm.expectRevert(JudgeCourt.CommitClosed.selector);
        court.commit(caseId, bytes32(uint256(1)));
    }

    /// Rule 13: two matching reveals are a ruling; the case cannot close early.
    function test_twoMatchingReveals_ruleTheCase() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[3] memory seated = _draw(caseId);
        _commit(caseId, seated[0], JudgeCourt.Vote.PASS);
        _commit(caseId, seated[1], JudgeCourt.Vote.PASS);
        _commit(caseId, seated[2], JudgeCourt.Vote.FAIL);
        vm.warp(court.getCase(caseId).commitDeadline); // reserves stayed silent
        _reveal(caseId, seated[0], JudgeCourt.Vote.PASS);
        _reveal(caseId, seated[1], JudgeCourt.Vote.PASS);

        vm.expectRevert(CampaignEscrow.NothingToSettle.selector); // the third may still reveal
        _settle(id);

        vm.warp(court.getCase(caseId).revealDeadline);
        _settle(id);
        assertEq(uint8(court.getCase(caseId).outcome), uint8(JudgeCourt.Outcome.PASS));

        // Rules 14, 15, 16: committing without revealing counts as absent.
        assertEq(court.balanceOf(seated[0]), FEE + BOND / 2);
        assertEq(court.balanceOf(seated[1]), FEE + BOND / 2);
        assertEq(court.balanceOf(seated[2]), 0);
        assertEq(court.stakeOf(seated[2]), STAKE - BOND);
        assertEq(court.stakeOf(seated[0]), STAKE);
        assertEq(escrow.getCampaign(id).judgePaid, 2 * FEE);
        // Rule 13b: two PASS votes are a ruling of this court, not yet a PASS of the milestone.
        assertEq(uint8(_milestone(id).stage), uint8(CampaignEscrow.CourtStage.EXTENSION));
        assertEq(escrow.getCampaign(id).creatorCredited, 0);
    }

    // ------------------------------------------------------ 4.3b reserve Judges

    /// Rule 10b: a reserve's vote takes the place of a seat that gave none, so the court rules
    /// instead of ending void.
    function test_reserve_replacesAbsentSeat() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[7] memory s = _drawWithReserves(caseId);
        _commit(caseId, s[0], JudgeCourt.Vote.PASS);
        _commit(caseId, s[1], JudgeCourt.Vote.FAIL);
        _commit(caseId, s[3], JudgeCourt.Vote.PASS); // first reserve; seat 2 is absent
        _commit(caseId, s[4], JudgeCourt.Vote.FAIL); // second reserve
        vm.warp(court.getCase(caseId).commitDeadline);
        _reveal(caseId, s[0], JudgeCourt.Vote.PASS);
        _reveal(caseId, s[1], JudgeCourt.Vote.FAIL);
        _reveal(caseId, s[3], JudgeCourt.Vote.PASS);
        _reveal(caseId, s[4], JudgeCourt.Vote.FAIL);
        escrow.settle(id); // everyone who committed has revealed

        JudgeCourt.Case memory c = court.getCase(caseId);
        assertEq(uint8(c.outcome), uint8(JudgeCourt.Outcome.PASS)); // PASS, FAIL, PASS
        assertEq(c.counted, 1 | 2 | 8);
        assertEq(escrow.getCampaign(id).judgePaid, 3 * FEE);
        // The absent seat's stake is shared by the three whose votes counted.
        assertEq(court.stakeOf(s[2]), STAKE - BOND);
        assertEq(court.balanceOf(s[0]), FEE + BOND / 3);
        assertEq(court.balanceOf(s[3]), FEE + BOND / 3);
        // The second reserve was not needed: no fee, no penalty, stake free again.
        assertEq(court.balanceOf(s[4]), 0);
        assertEq(court.stakeOf(s[4]), STAKE);
        assertEq(court.seatedCase(s[4]), 0);
        assertEq(court.lockedOf(s[4]), 0);
        // Only counted PASS votes are held for the appeal period.
        assertEq(court.lockedOf(s[0]), BOND);
        assertEq(court.lockedOf(s[3]), BOND);
        assertEq(court.lockedOf(s[1]), 0);
    }

    /// Rules 10b, 26: a reserve's vote that was not counted is not held and not slashed.
    function test_reserve_uncountedPassVote_isNotSlashed() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[7] memory s = _drawWithReserves(caseId);
        for (uint256 i = 0; i < 4; i++) {
            _commit(caseId, s[i], JudgeCourt.Vote.PASS);
        }
        vm.warp(court.getCase(caseId).commitDeadline);
        for (uint256 i = 0; i < 4; i++) {
            _reveal(caseId, s[i], JudgeCourt.Vote.PASS);
        }
        escrow.settle(id);
        assertEq(court.lockedOf(s[3]), 0);

        vm.prank(alice);
        escrow.appeal(id);
        _runPanel(_caseOf(id), _fiveOf(JudgeCourt.Vote.FAIL));
        escrow.settle(id);
        assertEq(court.stakeOf(s[0]), STAKE - BOND); // counted PASS vote, overturned 5-0
        assertEq(court.stakeOf(s[3]), STAKE); // the reserve's vote decided nothing
    }

    /// Rule 10b: a reserve owes nothing until it commits; once it has, it must reveal.
    function test_reserve_owesAVoteOnlyAfterCommitting() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[7] memory s = _drawWithReserves(caseId);
        for (uint256 i = 0; i < 3; i++) {
            _commit(caseId, s[i], JudgeCourt.Vote.FAIL);
        }
        _commit(caseId, s[3], JudgeCourt.Vote.PASS); // commits, then stays silent
        vm.warp(court.getCase(caseId).commitDeadline);
        for (uint256 i = 0; i < 3; i++) {
            _reveal(caseId, s[i], JudgeCourt.Vote.FAIL);
        }
        vm.expectRevert(CampaignEscrow.NothingToSettle.selector); // the reserve may still reveal
        escrow.settle(id);
        vm.warp(court.getCase(caseId).revealDeadline);
        escrow.settle(id);

        assertEq(court.stakeOf(s[3]), STAKE - BOND); // committed and withheld: forfeits
        assertEq(court.stakeOf(s[4]), STAKE); // never committed: owed nothing
        assertEq(court.balanceOf(s[0]), FEE + BOND / 3);
    }

    /// Rule 10b: a reserve that committed has taken a position and cannot sit on a later court
    /// for the same evidence; one that stayed silent can.
    function test_reserve_thatCommitted_isExcludedLater() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[7] memory s = _drawWithReserves(caseId);
        _commit(caseId, s[0], JudgeCourt.Vote.PASS);
        _commit(caseId, s[1], JudgeCourt.Vote.PASS);
        _commit(caseId, s[2], JudgeCourt.Vote.FAIL);
        _commit(caseId, s[3], JudgeCourt.Vote.PASS);
        vm.warp(court.getCase(caseId).commitDeadline);
        _reveal(caseId, s[0], JudgeCourt.Vote.PASS);
        _reveal(caseId, s[1], JudgeCourt.Vote.PASS);
        _reveal(caseId, s[2], JudgeCourt.Vote.FAIL);
        _reveal(caseId, s[3], JudgeCourt.Vote.PASS);
        escrow.settle(id); // split PASS: an extension court opens
        uint256 extension = _caseOf(id);
        assertTrue(extension != caseId);

        vm.roll(block.number + 1);
        vm.prank(s[3]);
        vm.expectRevert(JudgeCourt.Conflicted.selector);
        court.claimSeat(extension);
        vm.prank(s[4]);
        court.claimSeat(extension);
    }

    // ---------------------------------------------------------- 4.4 Judge pay

    /// Rule 14: the minority Judge is paid the same fee and keeps the bond.
    function test_minorityJudge_isPaidAndNotSlashed() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[3] memory seated = _runCourt(
            caseId, _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL)
        );
        _settle(id);
        assertEq(court.balanceOf(seated[2]), FEE);
        assertEq(court.stakeOf(seated[2]), STAKE);

        uint256 before = usdc.balanceOf(seated[2]);
        vm.startPrank(seated[2]);
        court.withdraw();
        assertEq(usdc.balanceOf(seated[2]) - before, FEE);
        vm.expectRevert(JudgeCourt.NothingToWithdraw.selector);
        court.withdraw();
        vm.stopPrank();
    }

    /// Rule 15: an odd forfeited amount leaves its remainder locked.
    function test_forfeitedBond_remainderIsSunk() public {
        CampaignEscrow odd =
            new CampaignEscrow(usdc, USDC, 3 * DAY, 2 * DAY, 0, BOND + 1, 0, 0, DAY, DAY, DAY);
        JudgeCourt oddCourt = odd.court();
        for (uint256 i = 0; i < 3; i++) {
            vm.startPrank(judges[i]);
            usdc.approve(address(oddCourt), type(uint256).max);
            oddCourt.stake(BOND + 1);
            vm.stopPrank();
        }
        uint256[] memory budgets = new uint256[](1);
        budgets[0] = 100 * USDC;
        uint64[] memory windows = new uint64[](1);
        windows[0] = DAY;
        vm.startPrank(creator);
        uint256 id = odd.createCampaign(
            100 * USDC, uint64(block.timestamp) + DAY, 0, 400, 3, budgets, windows, "t"
        );
        vm.stopPrank();
        vm.startPrank(alice);
        usdc.approve(address(odd), type(uint256).max);
        odd.contribute(id, 100 * USDC);
        vm.stopPrank();
        vm.prank(creator);
        odd.submitEvidence(id, "e");

        vm.roll(block.number + 1);
        for (uint256 i = 0; i < 3; i++) {
            vm.prank(judges[i]);
            oddCourt.claimSeat(1);
        }
        vm.warp(oddCourt.getCase(1).drawDeadline);
        address[9] memory seated = oddCourt.getCase(1).judges;
        for (uint256 i = 0; i < 2; i++) {
            bytes32 commitment = oddCourt.hashVote(
                1, seated[i], JudgeCourt.Vote.PASS, _salt(seated[i]), keccak256("reason")
            );
            vm.prank(seated[i]);
            oddCourt.commit(1, commitment);
        }
        vm.warp(oddCourt.getCase(1).commitDeadline);
        for (uint256 i = 0; i < 2; i++) {
            vm.prank(seated[i]);
            oddCourt.reveal(1, JudgeCourt.Vote.PASS, _salt(seated[i]), "reason");
        }
        vm.warp(oddCourt.getCase(1).revealDeadline);
        odd.settle(id);

        assertEq(oddCourt.sunk(), 1);
        assertEq(oddCourt.balanceOf(seated[0]), 4 * USDC + BOND / 2);
        assertEq(
            usdc.balanceOf(address(oddCourt)),
            oddCourt.stakesHeld() + oddCourt.totalBalances() + oddCourt.sunk()
        );
    }

    // ------------------------------------------- 4.5 three PASS votes, appeal

    /// Rule 22: the fee follows the milestone budget, at the rate frozen in the terms.
    function test_fee_followsMilestoneBudget() public {
        uint256 id = _create();
        CampaignEscrow.Milestone[] memory ms = escrow.getMilestones(id);
        assertEq(ms[0].fee, FEE);
        assertEq(ms[1].fee, FEE2);
        assertEq(escrow.getCampaign(id).feeBps, RATE);
    }

    /// Rule 13a: a reveal carries the Judge's reasons, and records where they were logged.
    function test_reveal_requiresReasons() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[3] memory seated = _draw(caseId);
        bytes32 commitment = court.hashVote(
            caseId, seated[0], JudgeCourt.Vote.PASS, _salt(seated[0]), keccak256("criterion 1 met")
        );
        vm.prank(seated[0]);
        court.commit(caseId, commitment);
        _commit(caseId, seated[1], JudgeCourt.Vote.PASS);
        _commit(caseId, seated[2], JudgeCourt.Vote.PASS);
        vm.warp(court.getCase(caseId).commitDeadline); // reserves stayed silent
        _reveal(caseId, seated[1], JudgeCourt.Vote.PASS);
        vm.startPrank(seated[0]);
        // The reasons were fixed when the vote was committed: another Judge's cannot be copied.
        vm.expectRevert(JudgeCourt.CommitmentMismatch.selector);
        court.reveal(caseId, JudgeCourt.Vote.PASS, _salt(seated[0]), "reason");
        vm.expectRevert(JudgeCourt.InvalidReason.selector);
        court.reveal(caseId, JudgeCourt.Vote.PASS, _salt(seated[0]), "");
        vm.expectRevert(JudgeCourt.InvalidReason.selector);
        court.reveal(caseId, JudgeCourt.Vote.PASS, _salt(seated[0]), string(new bytes(2049)));
        vm.roll(block.number + 7);
        court.reveal(caseId, JudgeCourt.Vote.PASS, _salt(seated[0]), "criterion 1 met");
        vm.stopPrank();
        assertEq(court.getCase(caseId).revealBlocks[0], block.number);
    }

    /// Rule 13b: a split PASS draws two more Judges, and one PASS vote from them completes it.
    function test_splitPass_drawsTwoMoreJudges() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(
            _submit(id), _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL)
        );
        escrow.settle(id);

        uint256 caseId = _caseOf(id);
        assertEq(court.getCase(caseId).size, 2);
        assertEq(uint8(_milestone(id).state), uint8(CampaignEscrow.MilestoneState.IN_REVIEW));
        vm.roll(block.number + 1);
        vm.prank(first[2]);
        vm.expectRevert(JudgeCourt.Conflicted.selector);
        court.claimSeat(caseId);

        address[5] memory more = _runPanel(caseId, _two(JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL));
        escrow.settle(id);
        assertEq(uint8(_milestone(id).state), uint8(CampaignEscrow.MilestoneState.APPEALABLE));
        assertEq(court.lockedOf(first[0]), BOND);
        assertEq(court.lockedOf(first[2]), 0); // voted FAIL: nothing to answer for
        assertEq(court.lockedOf(more[0]), BOND);
        assertEq(court.lockedOf(more[1]), 0);

        vm.warp(_milestone(id).deadline);
        escrow.settle(id);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 5 * FEE);
        assertEq(court.lockedOf(first[0]), 0);
        assertEq(court.lockedOf(more[0]), 0);
    }

    /// Rule 13b: without a third PASS vote the submission fails, and nobody is penalised.
    function test_splitPass_withoutThirdPassVote_fails() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(
            _submit(id), _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL)
        );
        escrow.settle(id);
        _runPanel(_caseOf(id), _two(JudgeCourt.Vote.FAIL, JudgeCourt.Vote.FAIL));
        escrow.settle(id);

        CampaignEscrow.Milestone memory m = _milestone(id);
        assertEq(uint8(m.state), uint8(CampaignEscrow.MilestoneState.AWAITING));
        assertEq(m.fees, 5 * FEE);
        assertEq(court.lockedOf(first[0]), 0);
        assertEq(court.stakeOf(first[0]), STAKE);
    }

    /// Rules 8, 13b: an extension that cannot form twice ends the campaign like any court.
    function test_extension_voidTwice_protocolFail() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(
            _submit(id), _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL)
        );
        escrow.settle(id);
        vm.warp(block.timestamp + DAY); // nobody claims a seat
        escrow.settle(id);
        vm.warp(block.timestamp + DAY);
        escrow.settle(id);
        assertEq(
            uint8(escrow.getCampaign(id).endReason), uint8(CampaignEscrow.EndReason.PROTOCOL_FAIL)
        );
        assertEq(escrow.getCampaign(id).refundPool, 1000 * USDC - 3 * FEE);
        assertEq(court.lockedOf(first[0]), 0);
    }

    /// Rules 22, 23: a PASS pays nobody until the appeal period is over, and the stake behind
    /// it stays locked that long.
    function test_pass_waitsForAppealPeriod() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(_submit(id), _allPass());
        escrow.settle(id);

        CampaignEscrow.Milestone memory m = _milestone(id);
        assertEq(uint8(m.state), uint8(CampaignEscrow.MilestoneState.APPEALABLE));
        assertEq(m.deadline, block.timestamp + 2 * DAY);
        assertEq(escrow.getCampaign(id).creatorCredited, 0);
        vm.prank(creator); // nobody can hurry a PASS along
        vm.expectRevert(CampaignEscrow.NothingToSettle.selector);
        escrow.settle(id);

        // The Judge is free to sit again, but not with the stake that backs this ruling.
        assertEq(court.seatedCase(first[0]), 0);
        assertEq(court.lockedOf(first[0]), BOND);
        vm.startPrank(first[0]);
        vm.expectRevert(JudgeCourt.InsufficientStake.selector);
        court.unstake(STAKE - BOND + 1);
        court.unstake(STAKE - BOND);
        vm.stopPrank();
        uint256 other = _submit(_createFunded());
        vm.roll(block.number + 1);
        vm.prank(first[0]);
        vm.expectRevert(JudgeCourt.StakeTooLow.selector);
        court.claimSeat(other);

        vm.warp(m.deadline);
        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.AppealClosed.selector);
        escrow.appeal(id);
        escrow.settle(id);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 3 * FEE);
        assertEq(court.lockedOf(first[0]), 0);
        vm.prank(first[0]);
        court.unstake(BOND);
    }

    /// Rule 22: a FAIL is final at once; the creator's second chance is the correction.
    function test_fail_cannotBeAppealed() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allFail());
        escrow.settle(id);
        assertEq(uint8(_milestone(id).state), uint8(CampaignEscrow.MilestoneState.AWAITING));
        vm.prank(creator);
        vm.expectRevert(CampaignEscrow.WrongState.selector);
        escrow.appeal(id);
    }

    /// Rule 23: anyone may appeal a PASS, once per submission.
    function test_appeal_anyoneOnce() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allPass());
        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.WrongState.selector); // no ruling yet
        escrow.appeal(id);
        escrow.settle(id);

        address stranger = makeAddr("stranger");
        _fundAccount(stranger);
        uint256 before = usdc.balanceOf(stranger);
        vm.prank(stranger);
        escrow.appeal(id);
        assertEq(before - usdc.balanceOf(stranger), APPEAL_BOND);
        assertEq(escrow.appealBond(id, 0), APPEAL_BOND);
        assertEq(escrow.bondsHeld(), APPEAL_BOND);
        assertEq(court.getCase(_caseOf(id)).size, 5);
        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.WrongState.selector);
        escrow.appeal(id);
    }

    /// Rules 24-26: five new Judges overturn a PASS. The Judges who voted PASS lose their
    /// stake; half rewards the appellant, the rest pays the appeal court and returns fees.
    function test_appeal_overturnsPass() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(_submit(id), _allPass());
        escrow.settle(id);

        uint256 before = usdc.balanceOf(alice);
        vm.prank(alice);
        escrow.appeal(id);
        uint256 caseId = _caseOf(id);
        vm.roll(block.number + 1);
        vm.prank(first[0]);
        vm.expectRevert(JudgeCourt.Conflicted.selector);
        court.claimSeat(caseId);

        address[5] memory second = _runPanel(caseId, _fiveOf(JudgeCourt.Vote.FAIL));
        for (uint256 i = 0; i < 5; i++) {
            for (uint256 j = 0; j < 3; j++) {
                assertTrue(second[i] != first[j]);
            }
        }
        escrow.settle(id);

        CampaignEscrow.Milestone memory m = _milestone(id);
        assertEq(uint8(m.state), uint8(CampaignEscrow.MilestoneState.AWAITING)); // correction
        assertEq(escrow.getCampaign(id).creatorCredited, 0);
        for (uint256 i = 0; i < 3; i++) {
            assertEq(court.stakeOf(first[i]), STAKE - BOND);
            assertEq(court.lockedOf(first[i]), 0);
        }
        // 90 slashed: 45 to the appellant, 30 to the appeal court, 15 back to the milestone.
        assertEq(m.fees, 3 * FEE - 15 * USDC);
        assertEq(escrow.getCampaign(id).judgePaid, m.fees);
        assertEq(escrow.bondCredit(alice), APPEAL_BOND + 45 * USDC);
        assertEq(court.balanceOf(second[0]), FEE);
        vm.prank(alice);
        escrow.withdrawBond();
        assertEq(usdc.balanceOf(alice) - before, 45 * USDC);
        assertEq(escrow.bondsHeld(), 0);
        assertEq(usdc.balanceOf(address(escrow)), 1000 * USDC - m.fees);
        assertEq(
            usdc.balanceOf(address(court)),
            court.stakesHeld() + court.totalBalances() + court.sunk()
        );
        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.NothingToClaim.selector);
        escrow.withdrawBond();
    }

    /// Rule 25: an appeal court split three to two overturns too, but takes half the stake.
    function test_appeal_overturnedBySplitCourt_slashesHalf() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(_submit(id), _allPass());
        escrow.settle(id);
        vm.prank(bob);
        escrow.appeal(id);
        _runPanel(
            _caseOf(id),
            _five(
                JudgeCourt.Vote.FAIL,
                JudgeCourt.Vote.FAIL,
                JudgeCourt.Vote.FAIL,
                JudgeCourt.Vote.PASS,
                JudgeCourt.Vote.PASS
            )
        );
        escrow.settle(id);

        assertEq(court.stakeOf(first[0]), STAKE - BOND / 2);
        // 45 slashed: 22.5 to the appellant; the other 22.5 leave 7.5 of the appeal court's
        // 30 for the milestone to pay.
        assertEq(escrow.bondCredit(bob), APPEAL_BOND + 45 * USDC / 2);
        assertEq(_milestone(id).fees, 3 * FEE + 15 * USDC / 2);
    }

    /// Rule 26: an appeal that changes nothing pays its court and compensates the creator.
    function test_appeal_upheld_costsTheAppellant() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(_submit(id), _allPass());
        escrow.settle(id);
        vm.prank(bob);
        escrow.appeal(id);
        address[5] memory second = _runPanel(
            _caseOf(id),
            _five(
                JudgeCourt.Vote.PASS,
                JudgeCourt.Vote.PASS,
                JudgeCourt.Vote.PASS,
                JudgeCourt.Vote.FAIL,
                JudgeCourt.Vote.NONE
            )
        );
        escrow.settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(c.current, 1);
        assertEq(c.creatorCredited, 600 * USDC - 3 * FEE); // the milestone paid its own court only
        assertEq(c.judgePaid, 3 * FEE);
        assertEq(escrow.bondCredit(creator), 3 * FEE);
        assertEq(escrow.bondCredit(bob), FEE); // 8 fees, less 4 for the court and 3 for the creator
        assertEq(escrow.bondsHeld(), 4 * FEE);
        assertEq(court.balanceOf(second[0]), FEE + BOND / 4);
        assertEq(court.stakeOf(first[0]), STAKE);
        assertEq(court.lockedOf(first[0]), 0);
        assertEq(court.lockedOf(second[0]), 0); // an appeal court's ruling is final
        assertEq(usdc.balanceOf(address(escrow)), 1000 * USDC - 3 * FEE + 4 * FEE);
    }

    /// Rule 27: an appeal court that is void twice leaves the PASS in force.
    function test_appeal_voidTwice_passStands() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(_submit(id), _allPass());
        escrow.settle(id);
        vm.prank(bob);
        escrow.appeal(id);
        vm.warp(block.timestamp + DAY); // nobody claims a seat
        escrow.settle(id);
        assertEq(uint8(_milestone(id).state), uint8(CampaignEscrow.MilestoneState.IN_REVIEW));
        vm.warp(block.timestamp + DAY);
        escrow.settle(id);

        assertEq(escrow.getCampaign(id).current, 1);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 3 * FEE);
        assertEq(escrow.bondCredit(bob), APPEAL_BOND);
        assertEq(court.lockedOf(first[0]), 0);
        assertEq(court.stakeOf(first[0]), STAKE);
    }

    /// Rules 8, 24: an appeal court excludes the Judges of every earlier court on the same
    /// evidence: the first court, its extension, and a void appeal court.
    function test_appeal_excludesEveryEarlierCourt() public {
        uint256 id = _createFunded();
        address[3] memory first = _runCourt(
            _submit(id), _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL)
        );
        escrow.settle(id);
        address[5] memory more =
            _runPanel(_caseOf(id), _two(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS));
        escrow.settle(id);
        vm.prank(alice);
        escrow.appeal(id);
        address[5] memory voided = _runPanel(_caseOf(id), _fiveOf(JudgeCourt.Vote.NONE));
        escrow.settle(id); // void: the appeal court is formed once more

        uint256 caseId = _caseOf(id);
        vm.roll(block.number + 1);
        for (uint256 i = 0; i < 5; i++) {
            if (i < 3) {
                vm.prank(first[i]);
                vm.expectRevert(JudgeCourt.Conflicted.selector);
                court.claimSeat(caseId);
            }
            if (i < 2) {
                vm.prank(more[i]);
                vm.expectRevert(JudgeCourt.Conflicted.selector);
                court.claimSeat(caseId);
            }
            vm.prank(voided[i]);
            vm.expectRevert(JudgeCourt.Conflicted.selector);
            court.claimSeat(caseId);
        }
    }

    /// Rules 7, 25: an overturned PASS on the corrected submission ends the campaign, and the
    /// extension's PASS voters are slashed with the first court's.
    function test_correction_overturnedOnAppeal_refunds() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allFail());
        escrow.settle(id);
        _runCourt(
            _submit(id), _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL)
        );
        escrow.settle(id);
        address[5] memory more =
            _runPanel(_caseOf(id), _two(JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL));
        escrow.settle(id);
        vm.prank(alice);
        escrow.appeal(id);
        _runPanel(_caseOf(id), _fiveOf(JudgeCourt.Vote.FAIL));
        escrow.settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.VERDICT_FAIL));
        assertEq(court.stakeOf(more[0]), STAKE - BOND);
        assertEq(court.stakeOf(more[1]), STAKE);
        // Three PASS voters lost 90: 45 to the appellant, 30 to the appeal court, 15 back.
        // Fees before the appeal: 3 + 3 + 2 courts' worth.
        assertEq(c.judgePaid, 8 * FEE - 15 * USDC);
        assertEq(c.refundPool, 1000 * USDC - c.judgePaid);
        assertEq(usdc.balanceOf(address(escrow)), c.refundPool + escrow.bondsHeld());
    }

    // ------------------------------------------------------- 4.6 authority

    /// Rules 20, 21.
    function test_textBlocks_recordWhereTermsAndEvidenceWereLogged() public {
        vm.roll(100);
        uint256 id = _createFunded();
        vm.roll(250);
        _submit(id);
        uint64[] memory blocks = escrow.textBlocks(id);
        assertEq(blocks.length, 2);
        assertEq(blocks[0], 100);
        assertEq(blocks[1], 250);
    }

    function test_onlyRolesCanAct() public {
        uint256 id = _createFunded();

        vm.expectRevert(JudgeCourt.NotEscrow.selector);
        court.openCase(id, 0, bytes32(0), 0, 0, 0, 3);

        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.NotCreator.selector);
        escrow.submitEvidence(id, "e");

        uint256 caseId = _submit(id);
        _runCourt(caseId, _allPass());
        vm.expectRevert(JudgeCourt.NotEscrow.selector); // rulings are applied only through settle
        court.close(caseId, true);
        vm.expectRevert(JudgeCourt.NotEscrow.selector);
        court.resolve(caseId, 10_000);

        vm.prank(alice); // anyone may settle
        _settle(id);

        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.NotCreator.selector);
        escrow.withdrawCreator(id);

        vm.expectRevert(CampaignEscrow.UnknownCampaign.selector);
        escrow.settle(999);
    }

    /// Rule 17: refunds are only open in REFUNDING.
    function test_refund_closedWhileActive() public {
        uint256 id = _createFunded();
        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.WrongState.selector);
        escrow.claimRefund(id);
    }
}
