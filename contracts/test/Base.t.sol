// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { Test } from "forge-std/Test.sol";
import { MockUSDC } from "../src/MockUSDC.sol";
import { CampaignEscrow } from "../src/CampaignEscrow.sol";
import { JudgeCourt } from "../src/JudgeCourt.sol";

/// Shared deployment and helpers. Amounts are in MockUSDC base units (6 decimals).
abstract contract Base is Test {
    uint256 internal constant USDC = 1e6;
    /// Stake locked per seat on a case about the first milestone: 5% of its 600 USDC budget.
    uint256 internal constant BOND = 30 * USDC;
    uint256 internal constant STAKE = 100 * USDC;
    /// Judge fee rate of the fixture campaign: 1% of each milestone budget.
    uint256 internal constant RATE = 100;
    /// Fee per Judge on the first (600 USDC) and second (400 USDC) milestone.
    uint256 internal constant FEE = 6 * USDC;
    uint256 internal constant FEE2 = 4 * USDC;
    /// Five fees for the appeal court plus three as compensation for the delay.
    uint256 internal constant APPEAL_BOND = 8 * FEE;
    uint64 internal constant DAY = 1 days;

    MockUSDC internal usdc;
    CampaignEscrow internal escrow;
    JudgeCourt internal court;

    address internal creator = makeAddr("creator");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address[] internal judges;

    function setUp() public virtual {
        usdc = new MockUSDC();
        // Stake: floor 20 USDC, 5% of the milestone budget, mature after one day.
        escrow = new CampaignEscrow(
            usdc, 1 * USDC, 3 * DAY, 2 * DAY, _depositBps(), 20 * USDC, 500, DAY, DAY, DAY, DAY
        );
        court = escrow.court();
        _fundAccount(creator);
        _fundAccount(alice);
        _fundAccount(bob);
        for (uint256 i = 0; i < 12; i++) {
            address judge = makeAddr(string.concat("judge", vm.toString(i)));
            judges.push(judge);
            _fundAccount(judge);
            vm.prank(judge);
            court.stake(STAKE);
        }
        vm.warp(block.timestamp + DAY + 1);
    }

    /// The creator deposit is off in the shared fixture; Deposit.t.sol turns it on.
    function _depositBps() internal pure virtual returns (uint256) {
        return 0;
    }

    /// Seats of the fixture campaign's first court; FiveSeats.t.sol asks for five.
    function _courtSize() internal pure virtual returns (uint8) {
        return 3;
    }

    function _fundAccount(address who) internal {
        usdc.mint(who, 1_000_000 * USDC);
        vm.startPrank(who);
        usdc.approve(address(escrow), type(uint256).max);
        usdc.approve(address(court), type(uint256).max);
        vm.stopPrank();
    }

    /// Two milestones of 600 and 400 USDC, goal 1,000, Judge fee 1%, 7 days to submit.
    function _create() internal returns (uint256 id) {
        return _createWith(0);
    }

    /// The same campaign funded by milestone, each later round open for five days.
    function _createStaged() internal returns (uint256 id) {
        return _createWith(5 * DAY);
    }

    function _createWith(uint64 roundWindow) internal returns (uint256 id) {
        uint256[] memory budgets = new uint256[](2);
        budgets[0] = 600 * USDC;
        budgets[1] = 400 * USDC;
        uint64[] memory windows = new uint64[](2);
        windows[0] = 7 * DAY;
        windows[1] = 7 * DAY;
        vm.prank(creator);
        id = escrow.createCampaign(
            1000 * USDC,
            uint64(block.timestamp) + 30 * DAY,
            roundWindow,
            RATE,
            _courtSize(),
            budgets,
            windows,
            "{terms}"
        );
    }

    /// Alice gives 700, Bob gives 300: the campaign becomes ACTIVE.
    function _createFunded() internal returns (uint256 id) {
        id = _create();
        vm.prank(alice);
        escrow.contribute(id, 700 * USDC);
        vm.prank(bob);
        escrow.contribute(id, 300 * USDC);
    }

    function _submit(uint256 id) internal returns (uint256 caseId) {
        vm.prank(creator);
        escrow.submitEvidence(id, "{evidence}");
        caseId = _caseOf(id);
    }

    function _caseOf(uint256 id) internal view returns (uint256) {
        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        return escrow.getMilestones(id)[c.current].caseId;
    }

    /// Every Judge of the fixture claims a seat; the lowest tickets keep theirs. Returns at the
    /// end of the claim period, with the court seated: its seats first, then the reserves.
    function _drawAll(uint256 caseId) internal returns (address[5] memory seated) {
        address[7] memory all = _drawWithReserves(caseId);
        for (uint256 i = 0; i < 5; i++) {
            seated[i] = all[i];
        }
    }

    function _drawWithReserves(uint256 caseId) internal returns (address[7] memory seated) {
        vm.roll(block.number + 1);
        for (uint256 i = 0; i < judges.length; i++) {
            vm.prank(judges[i]);
            try court.claimSeat(caseId) { } catch { }
        }
        vm.warp(court.getCase(caseId).drawDeadline);
        address[9] memory all = court.getCase(caseId).judges;
        for (uint256 i = 0; i < 7; i++) {
            seated[i] = all[i];
        }
    }

    function _draw(uint256 caseId) internal returns (address[3] memory seated) {
        address[5] memory all = _drawAll(caseId);
        seated = [all[0], all[1], all[2]];
    }

    function _salt(address judge) internal pure returns (bytes32) {
        return keccak256(abi.encode("salt", judge));
    }

    function _commit(uint256 caseId, address judge, JudgeCourt.Vote vote) internal {
        bytes32 commitment = court.hashVote(caseId, judge, vote, _salt(judge), keccak256("reason"));
        vm.prank(judge);
        court.commit(caseId, commitment);
    }

    function _reveal(uint256 caseId, address judge, JudgeCourt.Vote vote) internal {
        vm.prank(judge);
        court.reveal(caseId, vote, _salt(judge), "reason");
    }

    /// Seats a court of any size and plays it out. A seat given Vote.NONE neither commits nor
    /// reveals, and neither do the reserves. Leaves the case ready to close.
    function _runPanel(uint256 caseId, JudgeCourt.Vote[5] memory votes)
        internal
        returns (address[5] memory seated)
    {
        seated = _drawAll(caseId);
        JudgeCourt.Case memory c = court.getCase(caseId);
        uint256 voters;
        for (uint256 i = 0; i < c.size; i++) {
            if (votes[i] != JudgeCourt.Vote.NONE) {
                _commit(caseId, seated[i], votes[i]);
                voters++;
            }
        }
        vm.warp(c.commitDeadline); // the reserves stay silent, so reveals open at the deadline
        for (uint256 i = 0; i < c.size; i++) {
            if (votes[i] != JudgeCourt.Vote.NONE) _reveal(caseId, seated[i], votes[i]);
        }
        if (voters < c.size) vm.warp(c.revealDeadline);
    }

    /// A first court of three.
    function _runCourt(uint256 caseId, JudgeCourt.Vote[3] memory votes)
        internal
        returns (address[3] memory seated)
    {
        address[5] memory all = _runPanel(
            caseId, _five(votes[0], votes[1], votes[2], JudgeCourt.Vote.NONE, JudgeCourt.Vote.NONE)
        );
        seated = [all[0], all[1], all[2]];
    }

    function _five(
        JudgeCourt.Vote a,
        JudgeCourt.Vote b,
        JudgeCourt.Vote c,
        JudgeCourt.Vote d,
        JudgeCourt.Vote e
    ) internal pure returns (JudgeCourt.Vote[5] memory v) {
        v[0] = a;
        v[1] = b;
        v[2] = c;
        v[3] = d;
        v[4] = e;
    }

    /// Votes for the two Judges of an extension.
    function _two(JudgeCourt.Vote a, JudgeCourt.Vote b)
        internal
        pure
        returns (JudgeCourt.Vote[5] memory)
    {
        return _five(a, b, JudgeCourt.Vote.NONE, JudgeCourt.Vote.NONE, JudgeCourt.Vote.NONE);
    }

    function _fiveOf(JudgeCourt.Vote v) internal pure returns (JudgeCourt.Vote[5] memory) {
        return _five(v, v, v, v, v);
    }

    function _votes(JudgeCourt.Vote a, JudgeCourt.Vote b, JudgeCourt.Vote c)
        internal
        pure
        returns (JudgeCourt.Vote[3] memory v)
    {
        v[0] = a;
        v[1] = b;
        v[2] = c;
    }

    function _allPass() internal pure returns (JudgeCourt.Vote[3] memory) {
        return _votes(JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS, JudgeCourt.Vote.PASS);
    }

    function _allFail() internal pure returns (JudgeCourt.Vote[3] memory) {
        return _votes(JudgeCourt.Vote.FAIL, JudgeCourt.Vote.FAIL, JudgeCourt.Vote.FAIL);
    }

    function _nobody() internal pure returns (JudgeCourt.Vote[3] memory) {
        return _votes(JudgeCourt.Vote.NONE, JudgeCourt.Vote.NONE, JudgeCourt.Vote.NONE);
    }

    function _milestone(uint256 id) internal view returns (CampaignEscrow.Milestone memory) {
        return escrow.getMilestones(id)[escrow.getCampaign(id).current];
    }

    /// Settles, and when that leaves a ruling open to appeal, lets the appeal period run out
    /// unused and settles again.
    function _settle(uint256 id) internal {
        escrow.settle(id);
        CampaignEscrow.Campaign memory c = escrow.getCampaign(id);
        if (c.state != CampaignEscrow.CampaignState.ACTIVE) return;
        CampaignEscrow.Milestone memory m = escrow.getMilestones(id)[c.current];
        if (m.state != CampaignEscrow.MilestoneState.APPEALABLE) return;
        vm.warp(m.deadline);
        escrow.settle(id);
    }

    function _state(uint256 id) internal view returns (CampaignEscrow.CampaignState) {
        return escrow.getCampaign(id).state;
    }
}
