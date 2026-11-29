// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Base } from "./Base.t.sol";
import { CampaignEscrow } from "../src/CampaignEscrow.sol";
import { JudgeCourt } from "../src/JudgeCourt.sol";

/// SPEC v1.6: the creator's deposit (rules 5b, 5c) and an appeal bond paid by several people
/// (rule 23b). The fixture campaign has milestones of 600 and 400 USDC, so the deposit on the
/// first is 60 USDC.
contract DepositTest is Base {
    uint256 internal constant DEPOSIT = 60 * USDC;
    address internal dave = makeAddr("dave");

    function _depositBps() internal pure override returns (uint256) {
        return 1000;
    }

    function setUp() public override {
        super.setUp();
        _fundAccount(dave);
    }

    function _conserved(uint256 id) internal view {
        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        uint256 owed = c.state == CampaignEscrow.CampaignState.REFUNDING
            ? c.refundPool - c.refunded
            : c.raised - c.creatorWithdrawn - c.judgePaid;
        assertEq(usdc.balanceOf(address(escrow)), owed + escrow.bondsHeld() + escrow.depositsHeld());
    }

    function _provisionalPass(uint256 id) internal returns (address[3] memory first) {
        first = _runCourt(_submit(id), _allPass());
        escrow.settle(id);
    }

    // ------------------------------------------------------------ deposit

    /// Rule 5b: the deposit is taken with the first evidence and comes back when the
    /// milestone is paid.
    function test_deposit_takenWithFirstEvidence_returnedOnPass() public {
        uint256 id = _createFunded();
        uint256 before = usdc.balanceOf(creator);
        uint256 caseId = _submit(id);
        assertEq(before - usdc.balanceOf(creator), DEPOSIT);
        assertEq(escrow.depositsHeld(), DEPOSIT);
        assertEq(_milestone(id).deposit, DEPOSIT);
        _conserved(id);

        _runCourt(caseId, _allPass());
        _settle(id);
        assertEq(escrow.getMilestones(id)[0].deposit, 0);
        assertEq(escrow.depositsHeld(), 0);
        assertEq(escrow.bondCredit(creator), DEPOSIT);
        _conserved(id);
        vm.prank(creator);
        escrow.withdrawBond();
        assertEq(usdc.balanceOf(creator), before);
        _conserved(id);
    }

    /// Rule 5b: a creator who cannot post the deposit cannot open a court.
    function test_deposit_missing_blocksSubmission() public {
        uint256 id = _createFunded();
        vm.startPrank(creator);
        usdc.transfer(dave, usdc.balanceOf(creator) - DEPOSIT + 1);
        vm.expectRevert();
        escrow.submitEvidence(id, "{evidence}");
        vm.stopPrank();
    }

    /// Rule 5c: two FAIL rulings end the campaign and the deposit goes to the backers. The
    /// correction did not need a second deposit.
    function test_deposit_forfeitedAfterTwoFails() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allFail());
        escrow.settle(id);
        uint256 before = usdc.balanceOf(creator);
        _runCourt(_submit(id), _allFail());
        assertEq(usdc.balanceOf(creator), before);
        escrow.settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.VERDICT_FAIL));
        // Six Judge fees were spent and 60 came in: the backers get back more than they paid.
        assertEq(c.refundPool, 1000 * USDC - 6 * FEE + DEPOSIT);
        assertEq(escrow.depositsHeld(), 0);
        assertEq(escrow.bondCredit(creator), 0);
        _conserved(id);

        uint256 aliceBefore = usdc.balanceOf(alice);
        vm.prank(alice);
        escrow.claimRefund(id);
        assertEq(
            usdc.balanceOf(alice) - aliceBefore, 700 * (1000 * USDC - 6 * FEE + DEPOSIT) / 1000
        );
        vm.prank(bob);
        escrow.claimRefund(id);
        assertEq(usdc.balanceOf(address(escrow)), 0);
    }

    /// Rule 5c: walking away after one FAIL forfeits the deposit too. Otherwise a first
    /// submission of bad work would be a free draw.
    function test_deposit_forfeitedWhenCreatorGivesUpAfterAFail() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allFail());
        escrow.settle(id);
        vm.warp(block.timestamp + 3 * DAY);
        escrow.settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.SUBMISSION_MISSED));
        assertEq(c.refundPool, 1000 * USDC - 3 * FEE + DEPOSIT);
        _conserved(id);
    }

    /// Rule 5c: a deadline missed before any evidence costs the creator nothing: no deposit
    /// was ever posted.
    function test_deposit_nothingToForfeitWithoutASubmission() public {
        uint256 id = _createFunded();
        vm.warp(block.timestamp + 7 * DAY);
        escrow.settle(id);
        assertEq(escrow.getCampaign(id).refundPool, 1000 * USDC);
        assertEq(escrow.depositsHeld(), 0);
        _conserved(id);
    }

    /// Rule 5c: when no court could rule, nothing was held against the creator.
    function test_deposit_returnedWhenNoCourtRules() public {
        uint256 id = _createFunded();
        _submit(id);
        vm.warp(block.timestamp + DAY); // nobody claims a seat
        escrow.settle(id);
        vm.warp(block.timestamp + DAY);
        escrow.settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.PROTOCOL_FAIL));
        assertEq(c.refundPool, 1000 * USDC);
        assertEq(escrow.bondCredit(creator), DEPOSIT);
        assertEq(escrow.depositsHeld(), 0);
        _conserved(id);
    }

    /// Rule 5c: a PASS overturned on appeal is a FAIL like any other for the deposit.
    function test_deposit_forfeitedWhenAppealOverturnsTheCorrection() public {
        uint256 id = _createFunded();
        _runCourt(_submit(id), _allFail());
        escrow.settle(id);
        _provisionalPass(id);
        vm.prank(alice);
        escrow.appeal(id);
        _runPanel(_caseOf(id), _fiveOf(JudgeCourt.Vote.FAIL));
        escrow.settle(id);

        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        assertEq(uint8(c.endReason), uint8(CampaignEscrow.EndReason.VERDICT_FAIL));
        assertEq(c.refundPool, 1000 * USDC - c.judgePaid + DEPOSIT);
        assertEq(escrow.bondCredit(creator), 0);
        _conserved(id);
    }

    // ---------------------------------------------------- shared appeal bond

    /// Rule 23b: three people carry one appeal; the bond and the reward are shared in
    /// proportion to what each paid.
    function test_pool_threeBackersShareAnOverturn() public {
        uint256 id = _createFunded();
        _provisionalPass(id);

        vm.prank(alice);
        escrow.fundAppeal(id, 4 * FEE);
        vm.prank(bob);
        escrow.fundAppeal(id, 3 * FEE);
        assertEq(uint8(_milestone(id).state), uint8(CampaignEscrow.MilestoneState.APPEALABLE));
        assertEq(_milestone(id).appealRaised, 7 * FEE);
        (address[] memory backers, uint256[] memory amounts) = escrow.appealBackers(id);
        assertEq(backers.length, 2);
        assertEq(amounts[1], 3 * FEE);

        uint256 before = usdc.balanceOf(dave);
        vm.prank(dave);
        escrow.appeal(id); // pays what is missing: one fee
        assertEq(before - usdc.balanceOf(dave), FEE);
        assertEq(uint8(_milestone(id).state), uint8(CampaignEscrow.MilestoneState.IN_REVIEW));
        _conserved(id);

        _runPanel(_caseOf(id), _fiveOf(JudgeCourt.Vote.FAIL));
        escrow.settle(id);

        // The bond of 48 comes back with a reward of 45: 93 to share as 4 : 3 : 1.
        uint256 total = APPEAL_BOND + 45 * USDC;
        assertEq(escrow.bondCredit(alice), total * 4 / 8);
        assertEq(escrow.bondCredit(bob), total * 3 / 8);
        assertEq(escrow.bondCredit(dave), total - total * 4 / 8 - total * 3 / 8);
        assertEq(_milestone(id).appealRaised, 0);
        (backers,) = escrow.appealBackers(id);
        assertEq(backers.length, 0);
        _conserved(id);
    }

    /// Rule 23b: an appeal that changes nothing costs each backer in proportion.
    function test_pool_upheld_sharesTheCost() public {
        uint256 id = _createFunded();
        _provisionalPass(id);
        vm.prank(alice);
        escrow.fundAppeal(id, 6 * FEE);
        vm.prank(bob);
        escrow.fundAppeal(id, 2 * FEE);
        _runPanel(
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

        // Eight fees, less four for the court and three for the creator: one fee to share.
        assertEq(escrow.bondCredit(alice), FEE * 6 / 8);
        assertEq(escrow.bondCredit(bob), FEE - FEE * 6 / 8);
        assertEq(escrow.bondCredit(creator), 3 * FEE + DEPOSIT);
        _conserved(id);
    }

    /// Rule 23b: a bond that is not complete when the window closes goes back in full, and
    /// the PASS stands.
    function test_pool_incompleteBond_isReturned() public {
        uint256 id = _createFunded();
        _provisionalPass(id);
        vm.prank(alice);
        escrow.fundAppeal(id, 5 * FEE);
        vm.prank(bob);
        escrow.fundAppeal(id, 2 * FEE);

        vm.warp(block.timestamp + 2 * DAY);
        vm.prank(dave);
        vm.expectRevert(CampaignEscrow.AppealClosed.selector);
        escrow.fundAppeal(id, FEE);
        escrow.settle(id);

        assertEq(escrow.getCampaign(id).current, 1);
        assertEq(escrow.bondCredit(alice), 5 * FEE);
        assertEq(escrow.bondCredit(bob), 2 * FEE);
        assertEq(escrow.getMilestones(id)[0].appealRaised, 0);
        _conserved(id);
    }

    /// Rule 23b: a share is at least one Judge fee unless it completes the bond, and nobody
    /// pays more than is missing.
    function test_pool_shareSizes() public {
        uint256 id = _createFunded();
        _provisionalPass(id);
        vm.startPrank(alice);
        vm.expectRevert(CampaignEscrow.ContributionTooSmall.selector);
        escrow.fundAppeal(id, FEE - 1);
        vm.expectRevert(CampaignEscrow.ContributionTooSmall.selector);
        escrow.fundAppeal(id, 0);
        escrow.fundAppeal(id, 7 * FEE + FEE / 2);
        vm.stopPrank();

        uint256 before = usdc.balanceOf(bob);
        vm.prank(bob);
        escrow.fundAppeal(id, 1000 * USDC); // only the missing half fee is taken
        assertEq(before - usdc.balanceOf(bob), FEE / 2);
        assertEq(uint8(_milestone(id).stage), uint8(CampaignEscrow.CourtStage.APPEAL));
        assertEq(escrow.bondsHeld(), APPEAL_BOND);
    }

    /// Rule 23b: when no appeal court can rule, every share goes back.
    function test_pool_voidAppeal_returnsEveryShare() public {
        uint256 id = _createFunded();
        _provisionalPass(id);
        vm.prank(alice);
        escrow.fundAppeal(id, 3 * FEE);
        vm.prank(bob);
        escrow.appeal(id);
        vm.warp(block.timestamp + DAY);
        escrow.settle(id);
        vm.warp(block.timestamp + DAY);
        escrow.settle(id);

        assertEq(escrow.getCampaign(id).current, 1);
        assertEq(escrow.bondCredit(alice), 3 * FEE);
        assertEq(escrow.bondCredit(bob), 5 * FEE);
        _conserved(id);
    }
}
