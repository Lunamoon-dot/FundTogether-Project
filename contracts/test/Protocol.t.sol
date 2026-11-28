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
        escrow.createCampaign(99 * USDC, deadline, FEE, budgets, windows, "t");

        budgets[0] = 6 * FEE;
        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // budget must exceed six fees
        escrow.createCampaign(6 * FEE, deadline, FEE, budgets, windows, "t");

        budgets[0] = 100 * USDC;
        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // deadline in the past
        escrow.createCampaign(100 * USDC, uint64(block.timestamp), FEE, budgets, windows, "t");

        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // empty terms
        escrow.createCampaign(100 * USDC, deadline, FEE, budgets, windows, "");

        vm.expectRevert(CampaignEscrow.InvalidTerms.selector); // nine milestones
        escrow.createCampaign(
            100 * USDC, deadline, FEE, new uint256[](9), new uint64[](9), "t"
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
        escrow.settle(id);

        vm.warp(block.timestamp + 30 * DAY);
        vm.prank(bob);
        vm.expectRevert(CampaignEscrow.FundingClosed.selector);
        escrow.contribute(id, 300 * USDC);

        escrow.settle(id);
        assertEq(uint8(escrow.getCampaign(id).endReason), uint8(CampaignEscrow.EndReason.FUNDING_FAILED));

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

    // --------------------------------------------------------- 4.2 milestones

    /// Rules 5, 6: the whole happy path.
    function test_happyPath_completes() public {
        uint256 id = _createFunded();

        _runCourt(_submit(id), _allPass());
        escrow.settle(id);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 3 * FEE);
        assertEq(escrow.getCampaign(id).current, 1);

        _runCourt(_submit(id), _allPass());
        escrow.settle(id);
        assertEq(uint8(_state(id)), uint8(CampaignEscrow.CampaignState.COMPLETED));

        uint256 before = usdc.balanceOf(creator);
        vm.prank(creator);
        escrow.withdrawCreator(id);
        assertEq(usdc.balanceOf(creator) - before, 1000 * USDC - 6 * FEE);
        assertEq(usdc.balanceOf(address(escrow)), 0);
        assertEq(court.totalBalances(), 6 * FEE);
    }

    /// Rule 5.
    function test_missedSubmission_refundsEverything() public {
        uint256 id = _createFunded();
        vm.warp(block.timestamp + 7 * DAY);
        vm.prank(creator);
        vm.expectRevert(CampaignEscrow.SubmissionClosed.selector);
        escrow.submitEvidence(id, "late");

        escrow.settle(id);
        assertEq(
            uint8(escrow.getCampaign(id).endReason), uint8(CampaignEscrow.EndReason.SUBMISSION_MISSED)
        );
        assertEq(escrow.getCampaign(id).refundPool, 1000 * USDC);
    }

    /// Rule 17: a paid milestone is not reversed when a later one ends the campaign.
    function test_laterFailure_keepsEarlierPayout() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allPass());
        escrow.settle(id);

        vm.warp(block.timestamp + 7 * DAY);
        escrow.settle(id);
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
        escrow.settle(id);

        CampaignEscrow.Milestone memory m = escrow.getMilestones(id)[0];
        assertEq(uint8(m.state), uint8(CampaignEscrow.MilestoneState.AWAITING));
        assertEq(m.deadline, block.timestamp + 3 * DAY);
        assertTrue(court.inPool(first[0])); // Judges who revealed are back in the pool

        _runCourt(_submit(id), _allPass());
        escrow.settle(id);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 6 * FEE);
    }

    /// Rule 7, 17: second FAIL ends the campaign; backers bear the fees pro rata.
    function test_failTwice_refundsMinusFees() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allFail());
        escrow.settle(id);
        _runCourt(_submit(id), _votes(JudgeCourt.Vote.FAIL, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL));
        escrow.settle(id);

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
        escrow.settle(id);

        uint256 secondCase = _caseOf(id);
        assertTrue(secondCase != firstCase);
        assertEq(escrow.getCampaign(id).judgePaid, 0); // a void court earns no fee
        assertEq(court.balanceOf(first[0]), BOND / 2); // present Judges share the forfeited bond
        assertEq(court.balanceOf(first[1]), BOND / 2);
        assertFalse(court.inPool(first[2]));

        address[3] memory second = _runCourt(secondCase, _allPass());
        for (uint256 i = 0; i < 3; i++) {
            for (uint256 j = 0; j < 3; j++) {
                assertTrue(second[i] != first[j]);
            }
        }
        escrow.settle(id);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 3 * FEE);
    }

    /// Rule 8: a second void court ends the campaign as a protocol failure.
    function test_voidTwice_protocolFail_fullRefund() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _nobody());
        escrow.settle(id);
        _runCourt(_caseOf(id), _nobody());
        escrow.settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.PROTOCOL_FAIL));
        assertEq(c.refundPool, 1000 * USDC);
        assertEq(court.sunk(), 6 * BOND); // rule 15: nobody revealed, bonds are locked
        assertEq(court.poolSize(), 0);
    }

    /// Rules 10, 8: no court can be drawn from an empty pool; the draw deadline is an exit.
    function test_noJudges_drawTimesOutTwice() public {
        for (uint256 i = 0; i < judges.length; i++) {
            vm.prank(judges[i]);
            court.leave();
        }
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        vm.expectRevert(JudgeCourt.NotEnoughEligibleJudges.selector);
        court.draw(caseId);
        vm.expectRevert(CampaignEscrow.NothingToSettle.selector);
        escrow.settle(id);

        vm.warp(block.timestamp + DAY);
        vm.expectRevert(JudgeCourt.DrawClosed.selector);
        court.draw(caseId);
        escrow.settle(id);
        vm.warp(block.timestamp + DAY);
        escrow.settle(id);
        assertEq(uint8(escrow.getCampaign(id).endReason), uint8(CampaignEscrow.EndReason.PROTOCOL_FAIL));
    }

    // -------------------------------------------------------------- 4.3 court

    /// Rule 9.
    function test_pool_joinAndLeave() public {
        address judge = judges[0];
        vm.startPrank(judge);
        vm.expectRevert(JudgeCourt.AlreadyJudge.selector);
        court.join();
        uint256 before = usdc.balanceOf(judge);
        court.leave();
        assertEq(usdc.balanceOf(judge) - before, BOND);
        vm.expectRevert(JudgeCourt.NotInPool.selector);
        court.leave();
        vm.stopPrank();
    }

    /// Rule 9: a seated Judge cannot leave or join again.
    function test_seatedJudge_cannotLeave() public {
        uint256 id = _createFunded();
        address[3] memory seated = _draw(_submit(id));
        vm.startPrank(seated[0]);
        vm.expectRevert(JudgeCourt.NotInPool.selector);
        court.leave();
        vm.expectRevert(JudgeCourt.AlreadyJudge.selector);
        court.join();
        vm.stopPrank();
    }

    /// Rule 10: the creator and backers are never seated on their own campaign.
    function test_draw_excludesCreatorAndBackers() public {
        for (uint256 i = 3; i < judges.length; i++) {
            vm.prank(judges[i]);
            court.leave();
        }
        vm.prank(creator);
        court.join();
        vm.prank(alice);
        court.join();
        vm.prank(bob);
        court.join();

        uint256 id = _createFunded();
        address[3] memory seated = _draw(_submit(id));
        for (uint256 i = 0; i < 3; i++) {
            assertTrue(seated[i] != creator && seated[i] != alice && seated[i] != bob);
            assertTrue(seated[i] != seated[(i + 1) % 3]);
        }
    }

    /// Rule 10: with only conflicted or excluded Judges available, no court forms.
    function test_draw_revertsWithoutThreeEligible() public {
        for (uint256 i = 2; i < judges.length; i++) {
            vm.prank(judges[i]);
            court.leave();
        }
        vm.prank(alice);
        court.join();
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        vm.expectRevert(JudgeCourt.NotEnoughEligibleJudges.selector);
        court.draw(caseId);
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
        court.reveal(caseId, pass, _salt(seated[0]));

        // A Judge who copies another's commitment cannot reveal it: the hash binds the Judge.
        bytes32 copied = court.hashVote(caseId, seated[0], pass, _salt(seated[0]));
        vm.prank(seated[1]);
        court.commit(caseId, copied);
        _commit(caseId, seated[2], pass);

        vm.prank(seated[1]);
        vm.expectRevert(JudgeCourt.CommitmentMismatch.selector);
        court.reveal(caseId, pass, _salt(seated[0]));

        vm.prank(seated[0]);
        vm.expectRevert(JudgeCourt.CommitmentMismatch.selector); // a different vote
        court.reveal(caseId, JudgeCourt.Vote.FAIL, _salt(seated[0]));

        _reveal(caseId, seated[0], pass);
        vm.prank(seated[0]);
        vm.expectRevert(JudgeCourt.AlreadyRevealed.selector);
        court.reveal(caseId, pass, _salt(seated[0]));

        vm.warp(court.getCase(caseId).revealDeadline);
        vm.prank(seated[2]);
        vm.expectRevert(JudgeCourt.RevealClosed.selector);
        court.reveal(caseId, pass, _salt(seated[2]));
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
        _reveal(caseId, seated[0], JudgeCourt.Vote.PASS);
        _reveal(caseId, seated[1], JudgeCourt.Vote.PASS);

        vm.expectRevert(CampaignEscrow.NothingToSettle.selector); // the third may still reveal
        escrow.settle(id);

        vm.warp(court.getCase(caseId).revealDeadline);
        escrow.settle(id);
        assertEq(uint8(court.getCase(caseId).outcome), uint8(JudgeCourt.Outcome.PASS));

        // Rules 14, 15, 16: committing without revealing counts as absent.
        assertEq(court.balanceOf(seated[0]), FEE + BOND / 2);
        assertEq(court.balanceOf(seated[1]), FEE + BOND / 2);
        assertEq(court.balanceOf(seated[2]), 0);
        assertFalse(court.inPool(seated[2]));
        assertTrue(court.inPool(seated[0]));
        assertEq(escrow.getCampaign(id).judgePaid, 2 * FEE);
        assertEq(escrow.getCampaign(id).creatorCredited, 600 * USDC - 2 * FEE);
    }

    // ---------------------------------------------------------- 4.4 Judge pay

    /// Rule 14: the minority Judge is paid the same fee and keeps the bond.
    function test_minorityJudge_isPaidAndNotSlashed() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        address[3] memory seated = _runCourt(
            caseId, _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS, JudgeCourt.Vote.FAIL)
        );
        escrow.settle(id);
        assertEq(court.balanceOf(seated[2]), FEE);
        assertTrue(court.inPool(seated[2]));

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
        CampaignEscrow odd = new CampaignEscrow(usdc, USDC, 3 * DAY, BOND + 1, DAY, DAY, DAY);
        JudgeCourt oddCourt = odd.court();
        for (uint256 i = 0; i < 3; i++) {
            vm.startPrank(judges[i]);
            usdc.approve(address(oddCourt), type(uint256).max);
            oddCourt.join();
            vm.stopPrank();
        }
        uint256[] memory budgets = new uint256[](1);
        budgets[0] = 100 * USDC;
        uint64[] memory windows = new uint64[](1);
        windows[0] = DAY;
        vm.startPrank(creator);
        uint256 id =
            odd.createCampaign(100 * USDC, uint64(block.timestamp) + DAY, FEE, budgets, windows, "t");
        vm.stopPrank();
        vm.startPrank(alice);
        usdc.approve(address(odd), type(uint256).max);
        odd.contribute(id, 100 * USDC);
        vm.stopPrank();
        vm.prank(creator);
        odd.submitEvidence(id, "e");

        vm.roll(block.number + 1);
        oddCourt.draw(1);
        address[3] memory seated = oddCourt.getCase(1).judges;
        for (uint256 i = 0; i < 2; i++) {
            bytes32 commitment =
                oddCourt.hashVote(1, seated[i], JudgeCourt.Vote.PASS, _salt(seated[i]));
            vm.prank(seated[i]);
            oddCourt.commit(1, commitment);
        }
        vm.warp(oddCourt.getCase(1).commitDeadline);
        for (uint256 i = 0; i < 2; i++) {
            vm.prank(seated[i]);
            oddCourt.reveal(1, JudgeCourt.Vote.PASS, _salt(seated[i]));
        }
        vm.warp(oddCourt.getCase(1).revealDeadline);
        odd.settle(id);

        assertEq(oddCourt.sunk(), 1);
        assertEq(oddCourt.balanceOf(seated[0]), FEE + BOND / 2);
        assertEq(
            usdc.balanceOf(address(oddCourt)),
            oddCourt.bondsHeld() + oddCourt.totalBalances() + oddCourt.sunk()
        );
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
        court.openCase(id, 0, bytes32(0), 0, 0);

        vm.prank(alice);
        vm.expectRevert(CampaignEscrow.NotCreator.selector);
        escrow.submitEvidence(id, "e");

        uint256 caseId = _submit(id);
        _runCourt(caseId, _allPass());
        vm.expectRevert(JudgeCourt.NotEscrow.selector); // rulings are applied only through settle
        court.close(caseId);

        vm.prank(alice); // anyone may settle
        escrow.settle(id);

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
