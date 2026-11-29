// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Base } from "./Base.t.sol";
import { CampaignEscrow } from "../src/CampaignEscrow.sol";
import { JudgeCourt } from "../src/JudgeCourt.sol";

/// SPEC v1.7, rule 1b: a campaign may ask for a first court of five. A PASS then needs five
/// PASS votes, and the appeal court has seven seats.
contract FiveSeatsTest is Base {
    JudgeCourt.Vote internal constant P = JudgeCourt.Vote.PASS;
    JudgeCourt.Vote internal constant F = JudgeCourt.Vote.FAIL;

    function _courtSize() internal pure override returns (uint8) {
        return 5;
    }

    function setUp() public override {
        super.setUp();
        // A first court, its extension and an appeal court seat up to 14 different Judges.
        for (uint256 i = 12; i < 24; i++) {
            address judge = makeAddr(string.concat("judge", vm.toString(i)));
            judges.push(judge);
            _fundAccount(judge);
            vm.prank(judge);
            court.stake(STAKE);
        }
        vm.warp(block.timestamp + DAY + 1);
    }

    /// Seats the court; its first `votes.length` Judges commit and reveal those votes.
    function _play(uint256 caseId, JudgeCourt.Vote[] memory votes)
        internal
        returns (address[9] memory seated)
    {
        vm.roll(block.number + 1);
        for (uint256 i = 0; i < judges.length; i++) {
            vm.prank(judges[i]);
            try court.claimSeat(caseId) { } catch { }
        }
        JudgeCourt.Case memory c = court.getCase(caseId);
        vm.warp(c.drawDeadline);
        seated = court.getCase(caseId).judges;
        for (uint256 i = 0; i < votes.length; i++) {
            _commit(caseId, seated[i], votes[i]);
        }
        vm.warp(c.commitDeadline);
        for (uint256 i = 0; i < votes.length; i++) {
            _reveal(caseId, seated[i], votes[i]);
        }
        vm.warp(c.revealDeadline);
    }

    function _list(JudgeCourt.Vote[7] memory votes, uint256 count)
        internal
        pure
        returns (JudgeCourt.Vote[] memory out)
    {
        out = new JudgeCourt.Vote[](count);
        for (uint256 i = 0; i < count; i++) {
            out[i] = votes[i];
        }
    }

    function _provisionalPass(uint256 id) internal returns (address[9] memory first) {
        first = _play(_submit(id), _list([P, P, P, P, P, P, P], 5));
        escrow.settle(id);
    }

    function test_five_firstCourtHasFiveSeatsAndTwoReserves() public {
        uint256 id = _createFunded();
        uint256 caseId = _submit(id);
        _play(caseId, _list([P, P, P, P, P, P, P], 5));
        JudgeCourt.Case memory c = court.getCase(caseId);
        assertEq(c.size, 5);
        assertEq(c.seats, 7);
        assertEq(escrow.getCampaign(id).courtSize, 5);
    }

    /// Five PASS votes of five stand on their own.
    function test_five_unanimousPass_isProvisional() public {
        uint256 id = _createFunded();
        _provisionalPass(id);
        CampaignEscrow.Milestone memory m = _milestone(id);
        assertEq(uint8(m.state), uint8(CampaignEscrow.MilestoneState.APPEALABLE));
        assertEq(m.fees, 5 * FEE);
        assertEq(escrow.appealBond(id, 0), 10 * FEE); // seven fees for the court, three for the creator
    }

    /// Four PASS votes of five are a split PASS: two more Judges are drawn.
    function test_five_fourPassVotes_drawTwoMore() public {
        uint256 id = _createFunded();
        _play(_submit(id), _list([P, P, P, P, F, P, P], 5));
        escrow.settle(id);
        CampaignEscrow.Milestone memory m = _milestone(id);
        assertEq(uint8(m.stage), uint8(CampaignEscrow.CourtStage.EXTENSION));
        assertEq(court.getCase(m.caseId).size, 2);

        _play(m.caseId, _list([P, F, P, P, P, P, P], 2));
        escrow.settle(id);
        m = _milestone(id);
        assertEq(uint8(m.state), uint8(CampaignEscrow.MilestoneState.APPEALABLE));
        assertEq(m.fees, 7 * FEE);
    }

    /// Three FAIL votes of five are a FAIL at once.
    function test_five_threeFailVotes_fail() public {
        uint256 id = _createFunded();
        _play(_submit(id), _list([P, P, F, F, F, P, P], 5));
        escrow.settle(id);
        CampaignEscrow.Milestone memory m = _milestone(id);
        assertEq(uint8(m.state), uint8(CampaignEscrow.MilestoneState.AWAITING));
        assertEq(m.submissions, 1);
    }

    /// The appeal court has seven new Judges. Six FAIL votes take the whole stake of the five
    /// Judges who had voted PASS.
    function test_five_appealCourtOfSeven_overturns() public {
        uint256 id = _createFunded();
        address[9] memory first = _provisionalPass(id);
        vm.prank(alice);
        escrow.appeal(id);
        uint256 caseId = _caseOf(id);
        assertEq(court.getCase(caseId).size, 7);

        address[9] memory second = _play(caseId, _list([F, F, F, F, F, F, P], 7));
        for (uint256 i = 0; i < 7; i++) {
            for (uint256 j = 0; j < 5; j++) {
                assertTrue(second[i] != first[j]);
            }
        }
        escrow.settle(id);

        for (uint256 i = 0; i < 5; i++) {
            assertEq(court.stakeOf(first[i]), STAKE - BOND);
            assertEq(court.lockedOf(first[i]), 0);
        }
        // 150 slashed: 75 to the appellant; the other 75 pay the appeal court (42) and give
        // back the 30 the first court cost; the 3 still left go to the appellant too.
        CampaignEscrow.Milestone memory m = _milestone(id);
        assertEq(m.fees, 0);
        assertEq(escrow.bondCredit(alice), 10 * FEE + 78 * USDC);
        assertEq(usdc.balanceOf(address(escrow)), 1000 * USDC + escrow.bondsHeld());
        assertEq(
            usdc.balanceOf(address(court)),
            court.stakesHeld() + court.totalBalances() + court.sunk()
        );
    }

    /// Five FAIL votes of seven overturn too, but take half the stake.
    function test_five_appealCourtSplit_slashesHalf() public {
        uint256 id = _createFunded();
        address[9] memory first = _provisionalPass(id);
        vm.prank(bob);
        escrow.appeal(id);
        _play(_caseOf(id), _list([F, F, F, F, F, P, P], 7));
        escrow.settle(id);
        assertEq(uint8(_milestone(id).state), uint8(CampaignEscrow.MilestoneState.AWAITING));
        assertEq(court.stakeOf(first[0]), STAKE - BOND / 2);
    }

    /// Four PASS votes of seven uphold the PASS.
    function test_five_appealCourtUpholds() public {
        uint256 id = _createFunded();
        _provisionalPass(id);
        vm.prank(bob);
        escrow.appeal(id);
        _play(_caseOf(id), _list([P, P, P, P, F, F, F], 7));
        escrow.settle(id);
        assertEq(escrow.getCampaign(id).current, 1);
        assertEq(escrow.bondCredit(creator), 3 * FEE);
        assertEq(escrow.bondCredit(bob), 0); // ten fees: seven for the court, three for the creator
    }

    /// Five seats can cost a milestone 28 fees, so the fee rate must leave room for them.
    function test_five_feeRateMustLeaveRoom() public {
        uint256[] memory budgets = new uint256[](1);
        budgets[0] = 100 * USDC;
        uint64[] memory windows = new uint64[](1);
        windows[0] = DAY;
        uint64 deadline = uint64(block.timestamp) + DAY;
        assertEq(escrow.maxFees(3), 20);
        assertEq(escrow.maxFees(5), 28);
        escrow.createCampaign(100 * USDC, deadline, 0, 400, 3, budgets, windows, "t");
        vm.expectRevert(CampaignEscrow.InvalidTerms.selector);
        escrow.createCampaign(100 * USDC, deadline, 0, 400, 5, budgets, windows, "t");
        escrow.createCampaign(100 * USDC, deadline, 0, 350, 5, budgets, windows, "t");
    }

    function test_courtSize_onlyThreeOrFive() public {
        uint256[] memory budgets = new uint256[](1);
        budgets[0] = 100 * USDC;
        uint64[] memory windows = new uint64[](1);
        windows[0] = DAY;
        uint64 deadline = uint64(block.timestamp) + DAY;
        for (uint8 size = 0; size < 9; size++) {
            if (size == 3 || size == 5) continue;
            vm.expectRevert(CampaignEscrow.InvalidTerms.selector);
            escrow.createCampaign(100 * USDC, deadline, 0, RATE, size, budgets, windows, "t");
        }
    }
}
