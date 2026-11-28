// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { JudgeCourt, IConflictSource } from "./JudgeCourt.sol";

/// @title CampaignEscrow
/// @notice Campaign terms, contributions, milestone payouts and refunds. Holds all backer
///         money. See docs/SPEC.md. No address has any privilege beyond its role in the rules.
contract CampaignEscrow is ReentrancyGuard, IConflictSource {
    using SafeERC20 for IERC20;

    enum CampaignState {
        NONE,
        FUNDING,
        ACTIVE,
        COMPLETED,
        REFUNDING
    }
    enum MilestoneState {
        AWAITING,
        IN_REVIEW,
        PAID
    }
    enum EndReason {
        NONE,
        FUNDING_FAILED,
        SUBMISSION_MISSED,
        VERDICT_FAIL,
        PROTOCOL_FAIL
    }

    struct Campaign {
        address creator;
        CampaignState state;
        EndReason endReason;
        uint64 fundingDeadline;
        uint8 current; // index of the milestone in progress
        uint256 goal;
        uint256 judgeFee; // per Judge, per court with a ruling
        uint256 raised;
        uint256 creatorCredited;
        uint256 creatorWithdrawn;
        uint256 judgePaid;
        uint256 refundPool;
        uint256 refunded;
        bytes32 termsHash;
    }

    struct Milestone {
        uint256 budget;
        uint64 submitWindow;
        uint64 deadline; // submission deadline while AWAITING
        MilestoneState state;
        uint8 submissions; // 1 = first evidence, 2 = the single correction
        uint8 courts; // courts opened for the current submission (max 2)
        uint256 fees; // Judge fees charged to this milestone so far
        uint256 caseId;
        bytes32 evidenceHash;
    }

    uint256 public constant MAX_MILESTONES = 8;
    uint256 public constant MAX_TEXT_BYTES = 8192;
    /// A milestone sees at most two rulings (first evidence and one correction), three fees each.
    uint256 public constant MAX_FEES_PER_MILESTONE = 6;

    IERC20 public immutable token;
    JudgeCourt public immutable court;
    uint256 public immutable minContribution;
    uint64 public immutable correctionWindow;

    uint256 public campaignCount;
    mapping(uint256 => Campaign) private _campaigns;
    mapping(uint256 => Milestone[]) private _milestones;
    mapping(uint256 => uint64[]) private _textBlocks;
    mapping(uint256 => mapping(address => uint256)) public contributionOf;
    mapping(uint256 => mapping(address => bool)) public refundClaimed;

    event CampaignCreated(
        uint256 indexed campaignId,
        address indexed creator,
        uint256 goal,
        uint64 fundingDeadline,
        uint256 judgeFee,
        uint256[] budgets,
        uint64[] submitWindows,
        bytes32 termsHash,
        string terms
    );
    event Contributed(uint256 indexed campaignId, address indexed backer, uint256 amount);
    event CampaignFunded(uint256 indexed campaignId);
    event EvidenceSubmitted(
        uint256 indexed campaignId,
        uint256 indexed milestoneId,
        uint8 submission,
        uint256 caseId,
        bytes32 evidenceHash,
        string evidence
    );
    event CourtReopened(uint256 indexed campaignId, uint256 indexed milestoneId, uint256 caseId);
    event MilestonePassed(uint256 indexed campaignId, uint256 indexed milestoneId, uint256 payout);
    event MilestoneFailed(
        uint256 indexed campaignId, uint256 indexed milestoneId, uint64 correctionDeadline
    );
    event CampaignCompleted(uint256 indexed campaignId);
    event RefundsOpened(uint256 indexed campaignId, EndReason reason, uint256 refundPool);
    event RefundClaimed(uint256 indexed campaignId, address indexed backer, uint256 amount);
    event CreatorWithdrawn(uint256 indexed campaignId, address indexed creator, uint256 amount);

    error InvalidTerms();
    error UnknownCampaign();
    error WrongState();
    error FundingClosed();
    error ContributionTooSmall();
    error GoalExceeded();
    error NotCreator();
    error SubmissionClosed();
    error NothingToSettle();
    error NothingToClaim();

    constructor(
        IERC20 token_,
        uint256 minContribution_,
        uint64 correctionWindow_,
        uint256 stakeFloor_,
        uint256 stakeRateBps_,
        uint64 stakeMaturity_,
        uint64 drawWindow_,
        uint64 commitWindow_,
        uint64 revealWindow_
    ) {
        require(minContribution_ > 0 && correctionWindow_ > 0);
        token = token_;
        minContribution = minContribution_;
        correctionWindow = correctionWindow_;
        court = new JudgeCourt(
            token_,
            stakeFloor_,
            stakeRateBps_,
            stakeMaturity_,
            drawWindow_,
            commitWindow_,
            revealWindow_
        );
        // The court pulls Judge fees while closing a case. It is this contract's own child.
        token_.forceApprove(address(court), type(uint256).max);
    }

    // --------------------------------------------------------------- funding

    function createCampaign(
        uint256 goal,
        uint64 fundingDeadline,
        uint256 judgeFee,
        uint256[] calldata budgets,
        uint64[] calldata submitWindows,
        string calldata terms
    ) external returns (uint256 campaignId) {
        uint256 count = budgets.length;
        if (
            count == 0 || count > MAX_MILESTONES || submitWindows.length != count
                || fundingDeadline <= block.timestamp || bytes(terms).length == 0
                || bytes(terms).length > MAX_TEXT_BYTES
        ) revert InvalidTerms();

        campaignId = ++campaignCount;
        if (_storeMilestones(campaignId, judgeFee, budgets, submitWindows) != goal) {
            revert InvalidTerms();
        }

        Campaign storage c = _campaigns[campaignId];
        c.creator = msg.sender;
        c.state = CampaignState.FUNDING;
        c.fundingDeadline = fundingDeadline;
        c.goal = goal;
        c.judgeFee = judgeFee;
        c.termsHash = keccak256(bytes(terms));
        _textBlocks[campaignId].push(uint64(block.number));
        emit CampaignCreated(
            campaignId,
            msg.sender,
            goal,
            fundingDeadline,
            judgeFee,
            budgets,
            submitWindows,
            c.termsHash,
            terms
        );
    }

    function _storeMilestones(
        uint256 campaignId,
        uint256 judgeFee,
        uint256[] calldata budgets,
        uint64[] calldata submitWindows
    ) private returns (uint256 total) {
        for (uint256 i = 0; i < budgets.length; i++) {
            if (budgets[i] <= MAX_FEES_PER_MILESTONE * judgeFee || submitWindows[i] == 0) {
                revert InvalidTerms();
            }
            total += budgets[i];
            Milestone storage m = _milestones[campaignId].push();
            m.budget = budgets[i];
            m.submitWindow = submitWindows[i];
        }
    }

    function contribute(uint256 campaignId, uint256 amount) external nonReentrant {
        Campaign storage c = _campaign(campaignId);
        if (c.state != CampaignState.FUNDING) revert WrongState();
        if (block.timestamp >= c.fundingDeadline) revert FundingClosed();
        uint256 missing = c.goal - c.raised;
        if (amount > missing) revert GoalExceeded();
        if (amount == 0 || (amount < minContribution && amount != missing)) {
            revert ContributionTooSmall();
        }

        c.raised += amount;
        contributionOf[campaignId][msg.sender] += amount;
        token.safeTransferFrom(msg.sender, address(this), amount);
        emit Contributed(campaignId, msg.sender, amount);

        if (c.raised == c.goal) {
            c.state = CampaignState.ACTIVE;
            Milestone storage first = _milestones[campaignId][0];
            first.deadline = uint64(block.timestamp) + first.submitWindow;
            emit CampaignFunded(campaignId);
        }
    }

    // ------------------------------------------------------------ milestones

    function submitEvidence(uint256 campaignId, string calldata evidence) external {
        Campaign storage c = _campaign(campaignId);
        if (msg.sender != c.creator) revert NotCreator();
        if (c.state != CampaignState.ACTIVE) revert WrongState();
        Milestone storage m = _milestones[campaignId][c.current];
        if (m.state != MilestoneState.AWAITING) revert WrongState();
        if (block.timestamp >= m.deadline) revert SubmissionClosed();
        if (bytes(evidence).length == 0 || bytes(evidence).length > MAX_TEXT_BYTES) {
            revert InvalidTerms();
        }

        m.state = MilestoneState.IN_REVIEW;
        m.submissions++;
        m.courts = 1;
        m.evidenceHash = keccak256(bytes(evidence));
        m.caseId = court.openCase(campaignId, c.current, m.evidenceHash, c.judgeFee, m.budget, 0);
        _textBlocks[campaignId].push(uint64(block.number));
        emit EvidenceSubmitted(
            campaignId, c.current, m.submissions, m.caseId, m.evidenceHash, evidence
        );
    }

    /// @notice The single permissionless step that moves a campaign past a deadline or applies
    ///         a court ruling. Every non-terminal state can leave through here.
    function settle(uint256 campaignId) external nonReentrant {
        Campaign storage c = _campaign(campaignId);

        if (c.state == CampaignState.FUNDING) {
            if (block.timestamp < c.fundingDeadline) revert NothingToSettle();
            _openRefunds(campaignId, c, EndReason.FUNDING_FAILED);
            return;
        }
        if (c.state != CampaignState.ACTIVE) revert NothingToSettle();

        uint256 index = c.current;
        Milestone storage m = _milestones[campaignId][index];
        if (m.state == MilestoneState.AWAITING) {
            if (block.timestamp < m.deadline) revert NothingToSettle();
            _openRefunds(campaignId, c, EndReason.SUBMISSION_MISSED);
            return;
        }

        if (!court.canClose(m.caseId)) revert NothingToSettle();
        (JudgeCourt.Outcome outcome, uint256 feePaid) = court.close(m.caseId);
        m.fees += feePaid;
        c.judgePaid += feePaid;

        if (outcome == JudgeCourt.Outcome.PASS) {
            uint256 payout = m.budget - m.fees;
            m.state = MilestoneState.PAID;
            c.creatorCredited += payout;
            emit MilestonePassed(campaignId, index, payout);
            if (index + 1 == _milestones[campaignId].length) {
                c.state = CampaignState.COMPLETED;
                emit CampaignCompleted(campaignId);
            } else {
                c.current = uint8(index + 1);
                Milestone storage next = _milestones[campaignId][index + 1];
                next.deadline = uint64(block.timestamp) + next.submitWindow;
            }
        } else if (outcome == JudgeCourt.Outcome.FAIL) {
            if (m.submissions == 1) {
                m.state = MilestoneState.AWAITING;
                m.deadline = uint64(block.timestamp) + correctionWindow;
                emit MilestoneFailed(campaignId, index, m.deadline);
            } else {
                _openRefunds(campaignId, c, EndReason.VERDICT_FAIL);
            }
        } else {
            if (m.courts == 1) {
                m.courts = 2;
                m.caseId = court.openCase(
                    campaignId, index, m.evidenceHash, c.judgeFee, m.budget, m.caseId
                );
                emit CourtReopened(campaignId, index, m.caseId);
            } else {
                _openRefunds(campaignId, c, EndReason.PROTOCOL_FAIL);
            }
        }
    }

    // ---------------------------------------------------------------- payout

    function withdrawCreator(uint256 campaignId) external nonReentrant {
        Campaign storage c = _campaign(campaignId);
        if (msg.sender != c.creator) revert NotCreator();
        uint256 amount = c.creatorCredited - c.creatorWithdrawn;
        if (amount == 0) revert NothingToClaim();
        c.creatorWithdrawn += amount;
        token.safeTransfer(msg.sender, amount);
        emit CreatorWithdrawn(campaignId, msg.sender, amount);
    }

    function claimRefund(uint256 campaignId) external nonReentrant {
        Campaign storage c = _campaign(campaignId);
        if (c.state != CampaignState.REFUNDING) revert WrongState();
        uint256 contributed = contributionOf[campaignId][msg.sender];
        if (contributed == 0 || refundClaimed[campaignId][msg.sender]) revert NothingToClaim();
        refundClaimed[campaignId][msg.sender] = true;
        uint256 amount = contributed * c.refundPool / c.raised;
        c.refunded += amount;
        token.safeTransfer(msg.sender, amount);
        emit RefundClaimed(campaignId, msg.sender, amount);
    }

    // ----------------------------------------------------------------- views

    function isConflicted(uint256 campaignId, address who) external view returns (bool) {
        return who == _campaigns[campaignId].creator || contributionOf[campaignId][who] != 0;
    }

    function getCampaign(uint256 campaignId) external view returns (Campaign memory) {
        return _campaigns[campaignId];
    }

    function getMilestones(uint256 campaignId) external view returns (Milestone[] memory) {
        return _milestones[campaignId];
    }

    /// @notice Block numbers whose logs carry this campaign's terms and evidence text, in order:
    ///         the creation block, then one per evidence submission. Lets a client fetch the
    ///         text from exactly those blocks instead of scanning the chain.
    function textBlocks(uint256 campaignId) external view returns (uint64[] memory) {
        return _textBlocks[campaignId];
    }

    // -------------------------------------------------------------- internal

    function _campaign(uint256 campaignId) private view returns (Campaign storage c) {
        c = _campaigns[campaignId];
        if (c.state == CampaignState.NONE) revert UnknownCampaign();
    }

    function _openRefunds(uint256 campaignId, Campaign storage c, EndReason reason) private {
        c.state = CampaignState.REFUNDING;
        c.endReason = reason;
        c.refundPool = c.raised - c.creatorCredited - c.judgePaid;
        emit RefundsOpened(campaignId, reason, c.refundPool);
    }
}
