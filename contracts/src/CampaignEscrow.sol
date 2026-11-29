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
        PAID,
        APPEALABLE
    }
    /// Which court is ruling on the current submission.
    enum CourtStage {
        FIRST, // three or five Judges, as the campaign chose
        EXTENSION, // two more, after a split PASS
        APPEAL // two more than the first court, all new, after a PASS was appealed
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
        uint64 fundingDeadline; // of the round that is open
        uint64 roundWindow; // 0: the whole goal is raised at once; else: time to fund each later milestone
        uint8 current; // index of the milestone in progress
        uint8 courtSize; // seats of a first court: 3 or 5
        uint256 goal;
        uint256 feeBps; // Judge fee, as a share of each milestone budget
        uint256 raised;
        uint256 roundRaised; // raised in the current funding round
        uint256 creatorCredited;
        uint256 creatorWithdrawn;
        uint256 judgePaid;
        uint256 refundPool;
        uint256 refunded;
        bytes32 termsHash;
    }

    struct Milestone {
        uint256 budget;
        uint256 fee; // per Judge, per court with a ruling
        uint64 submitWindow;
        uint64 deadline; // to submit while AWAITING, to appeal while APPEALABLE
        MilestoneState state;
        uint8 submissions; // 1 = first evidence, 2 = the single correction
        uint8 courts; // courts opened at the current stage (max 2)
        CourtStage stage;
        uint256 appealRaised; // paid towards the appeal bond of the current submission
        uint256 fees; // Judge fees charged to this milestone so far
        uint256 deposit; // the creator's deposit, held until the milestone passes or ends
        uint256 caseId;
        uint256 firstCaseId; // first court's PASS whose Judges' stake is held; 0 = none
        uint256 extensionCaseId; // the same for the extension
        bytes32 evidenceHash;
    }

    uint256 public constant MAX_MILESTONES = 8;
    uint256 public constant MAX_TEXT_BYTES = 8192;
    uint256 public constant BPS = 10_000;
    /// An appeal court has this many more seats than the first court.
    uint256 public constant APPEAL_EXTRA_SEATS = 2;
    /// Part of the appeal bond that goes to the creator when the appeal changes nothing, in fees.
    uint256 public constant DELAY_COMPENSATION_FEES = 3;

    IERC20 public immutable token;
    JudgeCourt public immutable court;
    uint256 public immutable minContribution;
    uint64 public immutable correctionWindow;
    uint64 public immutable appealWindow;
    /// The creator's deposit with the first evidence of a milestone, as a share of its budget.
    /// It comes back when the milestone passes and goes to the backers when it ends in FAIL.
    uint256 public immutable depositBps;

    uint256 public campaignCount;
    mapping(uint256 => Campaign) private _campaigns;
    mapping(uint256 => Milestone[]) private _milestones;
    mapping(uint256 => uint64[]) private _textBlocks;
    mapping(uint256 => mapping(address => uint256)) public contributionOf;
    /// Contributions by funding round. A campaign funded at once has the single round 0; a
    /// campaign funded by milestone has one round per milestone.
    mapping(uint256 => mapping(uint256 => mapping(address => uint256))) public roundContributionOf;
    mapping(uint256 => mapping(address => bool)) public refundClaimed;
    /// Appeal bonds backing an open appeal, plus everything credited in `bondCredit` and not yet
    /// withdrawn (returned bonds, appeal rewards, delay compensation).
    uint256 public bondsHeld;
    mapping(address => uint256) public bondCredit;
    uint256 public depositsHeld;
    /// Who paid how much of the appeal bond of the campaign's current submission. At most
    /// ten entries: each is at least one fee, or whatever was still missing.
    mapping(uint256 => address[]) private _appealBackers;
    mapping(uint256 => uint256[]) private _appealAmounts;

    event CampaignCreated(
        uint256 indexed campaignId,
        address indexed creator,
        uint256 goal,
        uint64 fundingDeadline,
        uint256 feeBps,
        uint256[] budgets,
        uint64[] submitWindows,
        bytes32 termsHash,
        string terms
    );
    event Contributed(uint256 indexed campaignId, address indexed backer, uint256 amount);
    event CampaignFunded(uint256 indexed campaignId);
    /// Funding by milestone: the next milestone's budget can be contributed until `deadline`.
    event RoundOpened(uint256 indexed campaignId, uint256 indexed milestoneId, uint64 deadline);
    event EvidenceSubmitted(
        uint256 indexed campaignId,
        uint256 indexed milestoneId,
        uint8 submission,
        uint256 caseId,
        bytes32 evidenceHash,
        string evidence
    );
    event CourtReopened(uint256 indexed campaignId, uint256 indexed milestoneId, uint256 caseId);
    event CourtExtended(uint256 indexed campaignId, uint256 indexed milestoneId, uint256 caseId);
    /// A PASS that can be appealed until `appealDeadline`.
    event Ruled(uint256 indexed campaignId, uint256 indexed milestoneId, uint64 appealDeadline);
    event Appealed(
        uint256 indexed campaignId,
        uint256 indexed milestoneId,
        address indexed appellant,
        uint256 bond,
        uint256 caseId
    );
    /// A share of the appeal bond; the appeal opens once the bond is complete.
    event AppealFunded(
        uint256 indexed campaignId,
        uint256 indexed milestoneId,
        address indexed backer,
        uint256 amount,
        uint256 raised
    );
    event DepositPosted(uint256 indexed campaignId, uint256 indexed milestoneId, uint256 amount);
    /// `forfeited`: the milestone ended in FAIL and the deposit joined the refund pool.
    event DepositSettled(
        uint256 indexed campaignId, uint256 indexed milestoneId, uint256 amount, bool forfeited
    );
    /// `overturned` is false both when the appeal court agreed and when no appeal court ruled.
    /// `slashed` is the stake taken from the Judges who had voted PASS, `reward` the part of it
    /// paid to the appellant.
    event AppealResolved(
        uint256 indexed campaignId,
        uint256 indexed milestoneId,
        JudgeCourt.Outcome appealOutcome,
        bool overturned,
        uint256 slashed,
        uint256 reward
    );
    event BondWithdrawn(address indexed account, uint256 amount);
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
    error AppealClosed();

    constructor(
        IERC20 token_,
        uint256 minContribution_,
        uint64 correctionWindow_,
        uint64 appealWindow_,
        uint256 depositBps_,
        uint256 stakeFloor_,
        uint256 stakeRateBps_,
        uint64 stakeMaturity_,
        uint64 drawWindow_,
        uint64 commitWindow_,
        uint64 revealWindow_
    ) {
        require(minContribution_ > 0 && correctionWindow_ > 0 && appealWindow_ > 0);
        require(depositBps_ <= BPS);
        token = token_;
        minContribution = minContribution_;
        correctionWindow = correctionWindow_;
        appealWindow = appealWindow_;
        depositBps = depositBps_;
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

    /// @param roundWindow 0 to raise the whole goal before any work starts. Otherwise the
    ///        campaign is funded by milestone: `fundingDeadline` closes the round for the first
    ///        milestone, and each later milestone gets a round of this length once the one
    ///        before it has been paid.
    /// @param courtSize seats of the first court on each submission: 3, or 5 for fewer wrong
    ///        rulings at the price of more Judge fees. The appeal court has two more.
    function createCampaign(
        uint256 goal,
        uint64 fundingDeadline,
        uint64 roundWindow,
        uint256 feeBps,
        uint8 courtSize,
        uint256[] calldata budgets,
        uint64[] calldata submitWindows,
        string calldata terms
    ) external returns (uint256 campaignId) {
        if (
            budgets.length == 0 || budgets.length > MAX_MILESTONES
                || submitWindows.length != budgets.length || fundingDeadline <= block.timestamp
                || bytes(terms).length == 0 || bytes(terms).length > MAX_TEXT_BYTES
                || (courtSize != 3 && courtSize != 5)
        ) revert InvalidTerms();

        campaignId = ++campaignCount;
        if (
            _storeMilestones(campaignId, feeBps, maxFees(courtSize), budgets, submitWindows) != goal
        ) {
            revert InvalidTerms();
        }
        _storeCampaign(
            campaignId,
            goal,
            fundingDeadline,
            roundWindow,
            feeBps,
            courtSize,
            keccak256(bytes(terms))
        );
        emit CampaignCreated(
            campaignId,
            msg.sender,
            goal,
            fundingDeadline,
            feeBps,
            budgets,
            submitWindows,
            keccak256(bytes(terms)),
            terms
        );
    }

    function _storeCampaign(
        uint256 campaignId,
        uint256 goal,
        uint64 fundingDeadline,
        uint64 roundWindow,
        uint256 feeBps,
        uint8 courtSize,
        bytes32 termsHash
    ) private {
        Campaign storage c = _campaigns[campaignId];
        c.creator = msg.sender;
        c.state = CampaignState.FUNDING;
        c.fundingDeadline = fundingDeadline;
        c.roundWindow = roundWindow;
        c.goal = goal;
        c.feeBps = feeBps;
        c.courtSize = courtSize;
        c.termsHash = termsHash;
        _textBlocks[campaignId].push(uint64(block.number));
    }

    function _storeMilestones(
        uint256 campaignId,
        uint256 feeBps,
        uint256 feeCap,
        uint256[] calldata budgets,
        uint64[] calldata submitWindows
    ) private returns (uint256 total) {
        if (feeBps >= BPS) revert InvalidTerms();
        for (uint256 i = 0; i < budgets.length; i++) {
            uint256 fee = budgets[i] * feeBps / BPS;
            // Judges are paid, and the worst case of fees still leaves the creator something.
            if (fee == 0 || budgets[i] <= feeCap * fee || submitWindows[i] == 0) {
                revert InvalidTerms();
            }
            total += budgets[i];
            Milestone storage m = _milestones[campaignId].push();
            m.budget = budgets[i];
            m.fee = fee;
            m.submitWindow = submitWindows[i];
        }
    }

    function contribute(uint256 campaignId, uint256 amount) external nonReentrant {
        Campaign storage c = _campaign(campaignId);
        if (c.state != CampaignState.FUNDING) revert WrongState();
        if (block.timestamp >= c.fundingDeadline) revert FundingClosed();
        uint256 missing = _roundTarget(campaignId, c) - c.raised;
        if (amount > missing) revert GoalExceeded();
        if (amount == 0 || (amount < minContribution && amount != missing)) {
            revert ContributionTooSmall();
        }

        c.raised += amount;
        c.roundRaised += amount;
        contributionOf[campaignId][msg.sender] += amount;
        roundContributionOf[campaignId][_round(c)][msg.sender] += amount;
        token.safeTransferFrom(msg.sender, address(this), amount);
        emit Contributed(campaignId, msg.sender, amount);

        if (amount == missing) {
            c.state = CampaignState.ACTIVE;
            Milestone storage next = _milestones[campaignId][c.current];
            next.deadline = uint64(block.timestamp) + next.submitWindow;
            emit CampaignFunded(campaignId);
        }
    }

    // ------------------------------------------------------------ milestones

    function submitEvidence(uint256 campaignId, string calldata evidence) external nonReentrant {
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
        m.stage = CourtStage.FIRST;
        m.evidenceHash = keccak256(bytes(evidence));
        m.caseId = _openCourt(campaignId, c.current, m, 0);
        _textBlocks[campaignId].push(uint64(block.number));
        emit EvidenceSubmitted(
            campaignId, c.current, m.submissions, m.caseId, m.evidenceHash, evidence
        );
        if (m.submissions == 1) {
            // Posted once per milestone; the correction rides on the same deposit.
            uint256 deposit = m.budget * depositBps / BPS;
            if (deposit > 0) {
                m.deposit = deposit;
                depositsHeld += deposit;
                token.safeTransferFrom(msg.sender, address(this), deposit);
                emit DepositPosted(campaignId, c.current, deposit);
            }
        }
    }

    /// @notice Contests a PASS before it pays out. Anyone may appeal, once per submission.
    ///         Five Judges who have not seen the case decide; three FAIL votes overturn the
    ///         PASS. The appeal needs a bond: it comes back in full, with a reward taken from
    ///         the overturned Judges, when the appeal succeeds; when it changes nothing the
    ///         bond pays the appeal court and compensates the creator for the delay.
    ///         This pays whatever part of the bond is still missing.
    function appeal(uint256 campaignId) external nonReentrant {
        _fundAppeal(campaignId, type(uint256).max);
    }

    /// @notice Pays part of the appeal bond, so that several people can carry an appeal
    ///         together. Each share is at least one Judge fee. The appeal opens when the bond
    ///         is complete; if the window closes first, every share is returned. Outcomes are
    ///         shared in proportion to what each paid.
    function fundAppeal(uint256 campaignId, uint256 amount) external nonReentrant {
        _fundAppeal(campaignId, amount);
    }

    function _fundAppeal(uint256 campaignId, uint256 amount) private {
        Campaign storage c = _campaign(campaignId);
        if (c.state != CampaignState.ACTIVE) revert WrongState();
        uint256 index = c.current;
        Milestone storage m = _milestones[campaignId][index];
        if (m.state != MilestoneState.APPEALABLE) revert WrongState();
        if (block.timestamp >= m.deadline) revert AppealClosed();

        uint256 missing = appealBond(campaignId, index) - m.appealRaised;
        if (amount > missing) amount = missing;
        if (amount < m.fee && amount != missing) revert ContributionTooSmall();
        m.appealRaised += amount;
        bondsHeld += amount;
        _appealBackers[campaignId].push(msg.sender);
        _appealAmounts[campaignId].push(amount);
        emit AppealFunded(campaignId, index, msg.sender, amount, m.appealRaised);

        if (amount == missing) {
            m.stage = CourtStage.APPEAL;
            m.courts = 1;
            m.state = MilestoneState.IN_REVIEW;
            m.caseId = _openCourt(campaignId, index, m, m.caseId);
            emit Appealed(campaignId, index, msg.sender, m.appealRaised, m.caseId);
        }
        token.safeTransferFrom(msg.sender, address(this), amount);
    }

    /// Shares `total` among those who paid the appeal bond, in proportion to what each paid,
    /// and empties the pot. Rounding dust goes to whoever paid last.
    function _payAppealBackers(uint256 campaignId, Milestone storage m, uint256 total) private {
        address[] storage backers = _appealBackers[campaignId];
        uint256[] storage amounts = _appealAmounts[campaignId];
        uint256 count = backers.length;
        if (count == 0) return;
        uint256 raised = m.appealRaised;
        uint256 left = total;
        for (uint256 i = 0; i + 1 < count; i++) {
            uint256 share = total * amounts[i] / raised;
            left -= share;
            bondCredit[backers[i]] += share;
        }
        bondCredit[backers[count - 1]] += left;
        delete _appealBackers[campaignId];
        delete _appealAmounts[campaignId];
        m.appealRaised = 0;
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
        if (m.state == MilestoneState.APPEALABLE) {
            if (block.timestamp < m.deadline) revert NothingToSettle();
            // An appeal bond that was never completed goes back to those who paid into it.
            _payAppealBackers(campaignId, m, m.appealRaised);
            _resolveHeld(m, 0);
            _applyRuling(campaignId, c, index, m, JudgeCourt.Outcome.PASS);
            return;
        }

        if (!court.canClose(m.caseId)) revert NothingToSettle();
        CourtStage stage = m.stage;
        (JudgeCourt.Outcome outcome, uint256 feePaid, uint256 pass) =
            court.close(m.caseId, stage != CourtStage.APPEAL);

        if (outcome == JudgeCourt.Outcome.VOID) {
            if (m.courts == 1) {
                m.courts = 2;
                m.caseId = _openCourt(campaignId, index, m, m.caseId);
                emit CourtReopened(campaignId, index, m.caseId);
            } else if (stage == CourtStage.APPEAL) {
                // No appeal court could rule: the PASS stands and the bond goes back.
                _resolveHeld(m, 0);
                _payAppealBackers(campaignId, m, m.appealRaised);
                emit AppealResolved(campaignId, index, outcome, false, 0, 0);
                _applyRuling(campaignId, c, index, m, JudgeCourt.Outcome.PASS);
            } else {
                _resolveHeld(m, 0);
                _openRefunds(campaignId, c, EndReason.PROTOCOL_FAIL);
            }
            return;
        }

        if (stage == CourtStage.APPEAL) {
            _resolveAppeal(campaignId, c, index, m, outcome, feePaid, pass);
            return;
        }

        m.fees += feePaid;
        c.judgePaid += feePaid;
        if (outcome == JudgeCourt.Outcome.FAIL) {
            // Two FAIL votes of three, or no third PASS vote from the extension.
            _resolveHeld(m, 0);
            _applyRuling(campaignId, c, index, m, outcome);
        } else if (stage == CourtStage.FIRST && pass < c.courtSize) {
            // A split PASS does not stand on its own: a PASS needs as many PASS votes as the
            // first court has seats. Two more Judges are drawn, and one PASS vote from them
            // completes it.
            m.firstCaseId = m.caseId;
            m.stage = CourtStage.EXTENSION;
            m.courts = 1;
            m.caseId = _openCourt(campaignId, index, m, m.caseId);
            emit CourtExtended(campaignId, index, m.caseId);
        } else {
            if (stage == CourtStage.FIRST) m.firstCaseId = m.caseId;
            else m.extensionCaseId = m.caseId;
            m.state = MilestoneState.APPEALABLE;
            m.deadline = uint64(block.timestamp) + appealWindow;
            emit Ruled(campaignId, index, m.deadline);
        }
    }

    function _resolveAppeal(
        uint256 campaignId,
        Campaign storage c,
        uint256 index,
        Milestone storage m,
        JudgeCourt.Outcome outcome,
        uint256 feePaid,
        uint256 pass
    ) private {
        uint256 bond = appealBond(campaignId, index);
        if (outcome == JudgeCourt.Outcome.PASS) {
            // The appeal changed nothing: its court is paid out of the bond, and the creator
            // is compensated for the wait.
            _resolveHeld(m, 0);
            uint256 compensation = DELAY_COMPENSATION_FEES * m.fee;
            bondsHeld -= feePaid;
            bondCredit[c.creator] += compensation;
            _payAppealBackers(campaignId, m, bond - feePaid - compensation);
            emit AppealResolved(campaignId, index, outcome, false, 0, 0);
        } else {
            // Overturned. The Judges who voted PASS lose their stake: all of it when at most
            // one Judge of the appeal court voted PASS or stayed away, half otherwise.
            uint256 failVotes = feePaid / m.fee - pass;
            uint256 slashed =
                _resolveHeld(m, failVotes + 1 >= c.courtSize + APPEAL_EXTRA_SEATS ? BPS : BPS / 2);
            uint256 reward = slashed / 2;
            // The other half pays the appeal court, then gives back fees this submission
            // already cost the milestone. Whatever is still left also goes to the appellant.
            uint256 rest = slashed - reward;
            if (rest >= feePaid) {
                uint256 back = rest - feePaid;
                if (back > m.fees) {
                    reward += back - m.fees;
                    back = m.fees;
                }
                m.fees -= back;
                c.judgePaid -= back;
            } else {
                m.fees += feePaid - rest;
                c.judgePaid += feePaid - rest;
            }
            bondsHeld += reward;
            _payAppealBackers(campaignId, m, bond + reward);
            emit AppealResolved(campaignId, index, outcome, true, slashed, reward);
        }
        _applyRuling(campaignId, c, index, m, outcome);
    }

    /// @notice What an appeal needs: the fees of the appeal court plus the compensation the
    ///         creator receives if the appeal changes nothing.
    function appealBond(uint256 campaignId, uint256 milestoneId) public view returns (uint256) {
        return (_campaigns[campaignId].courtSize + APPEAL_EXTRA_SEATS + DELAY_COMPENSATION_FEES)
            * _milestones[campaignId][milestoneId].fee;
    }

    function _openCourt(uint256 campaignId, uint256 index, Milestone storage m, uint256 excluded)
        private
        returns (uint256)
    {
        uint8 first = _campaigns[campaignId].courtSize;
        uint8 size = m.stage == CourtStage.FIRST
            ? first
            : m.stage == CourtStage.EXTENSION ? 2 : first + uint8(APPEAL_EXTRA_SEATS);
        return court.openCase(campaignId, index, m.evidenceHash, m.fee, m.budget, excluded, size);
    }

    /// Ends the hold on the PASS votes behind the current submission, slashing them when a
    /// larger court overturned the ruling.
    function _resolveHeld(Milestone storage m, uint256 slashBps) private returns (uint256 slashed) {
        if (m.firstCaseId != 0) {
            slashed = court.resolve(m.firstCaseId, slashBps);
            m.firstCaseId = 0;
        }
        if (m.extensionCaseId != 0) {
            slashed += court.resolve(m.extensionCaseId, slashBps);
            m.extensionCaseId = 0;
        }
    }

    function _applyRuling(
        uint256 campaignId,
        Campaign storage c,
        uint256 index,
        Milestone storage m,
        JudgeCourt.Outcome outcome
    ) private {
        if (outcome == JudgeCourt.Outcome.PASS) {
            uint256 payout = m.budget - m.fees;
            m.state = MilestoneState.PAID;
            _returnDeposit(campaignId, c, index, m);
            c.creatorCredited += payout;
            emit MilestonePassed(campaignId, index, payout);
            if (index + 1 == _milestones[campaignId].length) {
                c.state = CampaignState.COMPLETED;
                emit CampaignCompleted(campaignId);
            } else if (c.roundWindow == 0) {
                c.current = uint8(index + 1);
                Milestone storage next = _milestones[campaignId][index + 1];
                next.deadline = uint64(block.timestamp) + next.submitWindow;
            } else {
                // Funded by milestone: backers have seen this result before paying for the next.
                c.current = uint8(index + 1);
                c.state = CampaignState.FUNDING;
                c.fundingDeadline = uint64(block.timestamp) + c.roundWindow;
                c.roundRaised = 0;
                emit RoundOpened(campaignId, index + 1, c.fundingDeadline);
            }
        } else if (m.submissions == 1) {
            m.state = MilestoneState.AWAITING;
            m.deadline = uint64(block.timestamp) + correctionWindow;
            emit MilestoneFailed(campaignId, index, m.deadline);
        } else {
            _openRefunds(campaignId, c, EndReason.VERDICT_FAIL);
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

    function withdrawBond() external nonReentrant {
        uint256 amount = bondCredit[msg.sender];
        if (amount == 0) revert NothingToClaim();
        bondCredit[msg.sender] = 0;
        bondsHeld -= amount;
        token.safeTransfer(msg.sender, amount);
        emit BondWithdrawn(msg.sender, amount);
    }

    function claimRefund(uint256 campaignId) external nonReentrant {
        Campaign storage c = _campaign(campaignId);
        if (c.state != CampaignState.REFUNDING) revert WrongState();
        // Only the round that was open or at work when the campaign ended is refunded: the
        // money of earlier rounds paid for milestones that passed.
        uint256 contributed = roundContributionOf[campaignId][_round(c)][msg.sender];
        if (contributed == 0 || refundClaimed[campaignId][msg.sender]) revert NothingToClaim();
        refundClaimed[campaignId][msg.sender] = true;
        uint256 amount = contributed * c.refundPool / c.roundRaised;
        c.refunded += amount;
        token.safeTransfer(msg.sender, amount);
        emit RefundClaimed(campaignId, msg.sender, amount);
    }

    // ----------------------------------------------------------------- views

    function isConflicted(uint256 campaignId, address who) external view returns (bool) {
        return who == _campaigns[campaignId].creator || contributionOf[campaignId][who] != 0;
    }

    /// @notice The most Judge fees one milestone can be charged. It sees at most two
    ///         submissions; each can cost a first court, an extension of two and, when an
    ///         appeal overturns the PASS, the appeal court: 20 fees with three seats, 28 with five.
    function maxFees(uint256 courtSize) public pure returns (uint256) {
        return 2 * (2 * courtSize + 2 + APPEAL_EXTRA_SEATS);
    }

    /// @notice Who has paid how much of the appeal bond of the current submission.
    function appealBackers(uint256 campaignId)
        external
        view
        returns (address[] memory backers, uint256[] memory amounts)
    {
        return (_appealBackers[campaignId], _appealAmounts[campaignId]);
    }

    /// @notice What the open funding round still needs; zero when no round is open.
    function fundingGap(uint256 campaignId) external view returns (uint256) {
        Campaign storage c = _campaigns[campaignId];
        if (c.state != CampaignState.FUNDING) return 0;
        return _roundTarget(campaignId, c) - c.raised;
    }

    /// @notice The funding round that is open, at work, or being refunded.
    function roundOf(uint256 campaignId) external view returns (uint256) {
        return _round(_campaigns[campaignId]);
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

    function _round(Campaign storage c) private view returns (uint256) {
        return c.roundWindow == 0 ? 0 : c.current;
    }

    /// Total the campaign must have raised when the open round is full.
    function _roundTarget(uint256 campaignId, Campaign storage c)
        private
        view
        returns (uint256 target)
    {
        if (c.roundWindow == 0) return c.goal;
        Milestone[] storage ms = _milestones[campaignId];
        for (uint256 i = 0; i <= c.current; i++) {
            target += ms[i].budget;
        }
    }

    function _returnDeposit(
        uint256 campaignId,
        Campaign storage c,
        uint256 index,
        Milestone storage m
    ) private {
        uint256 deposit = m.deposit;
        if (deposit == 0) return;
        m.deposit = 0;
        depositsHeld -= deposit;
        bondsHeld += deposit;
        bondCredit[c.creator] += deposit;
        emit DepositSettled(campaignId, index, deposit, false);
    }

    function _openRefunds(uint256 campaignId, Campaign storage c, EndReason reason) private {
        c.state = CampaignState.REFUNDING;
        c.endReason = reason;
        c.refundPool = c.raised - c.creatorCredited - c.judgePaid;
        Milestone storage m = _milestones[campaignId][c.current];
        if (reason == EndReason.PROTOCOL_FAIL) {
            // No court could rule: nothing was held against the creator.
            _returnDeposit(campaignId, c, c.current, m);
        } else if (m.deposit > 0) {
            // The milestone was refused, or the creator gave up after a FAIL: the deposit
            // makes up for the Judge fees the backers paid, and for their wait.
            depositsHeld -= m.deposit;
            c.refundPool += m.deposit;
            emit DepositSettled(campaignId, c.current, m.deposit, true);
            m.deposit = 0;
        }
        emit RefundsOpened(campaignId, reason, c.refundPool);
    }
}
