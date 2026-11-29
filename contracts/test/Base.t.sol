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
    uint256 internal constant APPEAL_BOND = 3 * FEE;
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
            usdc, 1 * USDC, 3 * DAY, 2 * DAY, 20 * USDC, 500, DAY, DAY, DAY, DAY
        );
        court = escrow.court();
        _fundAccount(creator);
        _fundAccount(alice);
        _fundAccount(bob);
        for (uint256 i = 0; i < 6; i++) {
            address judge = makeAddr(string.concat("judge", vm.toString(i)));
            judges.push(judge);
            _fundAccount(judge);
            vm.prank(judge);
            court.stake(STAKE);
        }
        vm.warp(block.timestamp + DAY + 1);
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
        uint256[] memory budgets = new uint256[](2);
        budgets[0] = 600 * USDC;
        budgets[1] = 400 * USDC;
        uint64[] memory windows = new uint64[](2);
        windows[0] = 7 * DAY;
        windows[1] = 7 * DAY;
        vm.prank(creator);
        id = escrow.createCampaign(
            1000 * USDC, uint64(block.timestamp) + 30 * DAY, RATE, budgets, windows, "{terms}"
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

    /// Every Judge of the fixture claims a seat; the three lowest tickets keep theirs. Returns
    /// at the end of the claim period, with the court seated.
    function _draw(uint256 caseId) internal returns (address[3] memory seated) {
        vm.roll(block.number + 1);
        for (uint256 i = 0; i < judges.length; i++) {
            vm.prank(judges[i]);
            try court.claimSeat(caseId) { } catch { }
        }
        vm.warp(court.getCase(caseId).drawDeadline);
        seated = court.getCase(caseId).judges;
    }

    function _salt(address judge) internal pure returns (bytes32) {
        return keccak256(abi.encode("salt", judge));
    }

    function _commit(uint256 caseId, address judge, JudgeCourt.Vote vote) internal {
        bytes32 commitment = court.hashVote(caseId, judge, vote, _salt(judge));
        vm.prank(judge);
        court.commit(caseId, commitment);
    }

    function _reveal(uint256 caseId, address judge, JudgeCourt.Vote vote) internal {
        vm.prank(judge);
        court.reveal(caseId, vote, _salt(judge), "reason");
    }

    /// Seats a court and plays it out. A seat given Vote.NONE neither commits nor reveals.
    /// Leaves the case ready to close.
    function _runCourt(uint256 caseId, JudgeCourt.Vote[3] memory votes)
        internal
        returns (address[3] memory seated)
    {
        seated = _draw(caseId);
        uint256 voters;
        for (uint256 i = 0; i < 3; i++) {
            if (votes[i] != JudgeCourt.Vote.NONE) {
                _commit(caseId, seated[i], votes[i]);
                voters++;
            }
        }
        JudgeCourt.Case memory c = court.getCase(caseId);
        if (voters < 3) vm.warp(c.commitDeadline);
        for (uint256 i = 0; i < 3; i++) {
            if (votes[i] != JudgeCourt.Vote.NONE) _reveal(caseId, seated[i], votes[i]);
        }
        if (voters < 3) vm.warp(c.revealDeadline);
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
