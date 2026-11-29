// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface IConflictSource {
    /// @return true when `who` may not judge cases of `campaignId` (creator or backer).
    function isConflicted(uint256 campaignId, address who) external view returns (bool);
}

/// @title JudgeCourt
/// @notice Judge stakes, three-Judge courts chosen by sortition, commit-reveal voting, fees.
///         See docs/SPEC.md sections 4.3 and 4.4. Only the escrow opens and closes cases.
///
///         Choosing a court: a case fixes who is eligible and how much stake it needs at the
///         moment it opens. Its seed is the hash of the block that opened it, which nobody
///         knows while that block is being built. Every eligible Judge then holds one ticket,
///         keccak(seed, judge); the three lowest tickets claimed before the deadline sit.
///         A ticket depends on nothing a participant can change afterwards, so the result
///         cannot be steered by timing a call or by joining, leaving or adding stake.
contract JudgeCourt is ReentrancyGuard {
    using SafeERC20 for IERC20;

    enum Vote {
        NONE,
        PASS,
        FAIL
    }
    enum Outcome {
        NONE,
        PASS,
        FAIL,
        VOID
    }
    enum CaseState {
        NONE,
        OPEN,
        CLOSED
    }

    struct Case {
        uint256 campaignId;
        uint256 milestoneId;
        bytes32 evidenceHash;
        uint256 fee;
        uint256 excludedCaseId;
        uint256 requiredStake; // locked per seat; forfeited by a Judge who does not reveal
        bytes32 seed; // zero until fixed from the hash of `seedBlock`
        CaseState state;
        Outcome outcome;
        uint64 seedBlock;
        uint64 openedAt;
        uint64 drawDeadline; // seats can be claimed before this
        uint64 commitDeadline;
        uint64 revealDeadline;
        uint8 seats;
        uint8 commits;
        uint8 reveals;
        address[3] judges;
        uint256[3] tickets;
        bytes32[3] commitments;
        Vote[3] votes;
        uint64[3] revealBlocks; // where each seat's reasons were logged
    }

    uint256 public constant COURT_SIZE = 3;
    uint256 public constant MAX_REASON_BYTES = 2048;
    /// EIP-2935 block-hash history. Where it exists a seed can be fixed for about 8,000 blocks
    /// after the case opened; elsewhere only for the 256 blocks the EVM itself remembers.
    address internal constant HISTORY = 0x0000F90827F1C53a10cb7A02335B175320002935;

    IERC20 public immutable token;
    address public immutable escrow;
    uint256 public immutable stakeFloor;
    uint256 public immutable stakeRateBps;
    uint64 public immutable stakeMaturity;
    uint64 public immutable drawWindow;
    uint64 public immutable commitWindow;
    uint64 public immutable revealWindow;

    uint256 public caseCount;
    mapping(uint256 => Case) private _cases;

    mapping(address => uint256) public stakeOf;
    mapping(address => uint64) public stakedSince; // time of the last stake increase; 0 = none
    mapping(address => uint256) public seatedCase; // case whose seat the Judge holds; 0 = none
    uint256 public judgeCount; // addresses with a stake

    mapping(address => uint256) public balanceOf; // fees and forfeited-stake shares to withdraw
    uint256 public totalBalances;
    uint256 public stakesHeld;
    uint256 public sunk; // forfeited stake nobody can claim

    event Staked(address indexed judge, uint256 amount, uint256 stake);
    event Unstaked(address indexed judge, uint256 amount, uint256 stake);
    event CaseOpened(
        uint256 indexed caseId,
        uint256 indexed campaignId,
        uint256 milestoneId,
        bytes32 evidenceHash,
        uint256 excludedCaseId,
        uint256 requiredStake,
        uint64 drawDeadline
    );
    event SeedFixed(uint256 indexed caseId, bytes32 seed);
    event SeatClaimed(uint256 indexed caseId, address indexed judge, uint256 ticket);
    event SeatLost(uint256 indexed caseId, address indexed judge);
    event VoteCommitted(uint256 indexed caseId, address indexed judge);
    event VoteRevealed(uint256 indexed caseId, address indexed judge, Vote vote, string reason);
    event StakeForfeited(uint256 indexed caseId, address indexed judge, uint256 amount);
    event CaseClosed(uint256 indexed caseId, Outcome outcome, uint256 feePaid);
    event Withdrawn(address indexed account, uint256 amount);

    error NotEscrow();
    error ZeroAmount();
    error StakeLocked();
    error InsufficientStake();
    error WrongCaseState();
    error DrawClosed();
    error SeedUnavailable();
    error AlreadySeated();
    error StakeTooLow();
    error StakeTooRecent();
    error Conflicted();
    error TicketTooHigh();
    error CourtNotSeated();
    error NotSeated();
    error CommitClosed();
    error AlreadyCommitted();
    error EmptyCommitment();
    error RevealNotOpen();
    error RevealClosed();
    error AlreadyRevealed();
    error NothingCommitted();
    error InvalidVote();
    error InvalidReason();
    error CommitmentMismatch();
    error NotReadyToClose();
    error NothingToWithdraw();

    constructor(
        IERC20 token_,
        uint256 stakeFloor_,
        uint256 stakeRateBps_,
        uint64 stakeMaturity_,
        uint64 drawWindow_,
        uint64 commitWindow_,
        uint64 revealWindow_
    ) {
        require(stakeFloor_ > 0 && stakeRateBps_ <= 10_000);
        require(drawWindow_ > 0 && commitWindow_ > 0 && revealWindow_ > 0);
        token = token_;
        escrow = msg.sender;
        stakeFloor = stakeFloor_;
        stakeRateBps = stakeRateBps_;
        stakeMaturity = stakeMaturity_;
        drawWindow = drawWindow_;
        commitWindow = commitWindow_;
        revealWindow = revealWindow_;
    }

    // ----------------------------------------------------------------- stake

    /// @notice Adds stake. A larger stake buys eligibility for larger cases and nothing else:
    ///         one ticket per address, one vote per seat. Any increase restarts the maturity
    ///         clock, so stake cannot be raised to qualify for a case that is already open.
    function stake(uint256 amount) external nonReentrant {
        if (amount == 0) revert ZeroAmount();
        if (stakeOf[msg.sender] == 0) judgeCount++;
        stakeOf[msg.sender] += amount;
        stakedSince[msg.sender] = uint64(block.timestamp);
        stakesHeld += amount;
        token.safeTransferFrom(msg.sender, address(this), amount);
        emit Staked(msg.sender, amount, stakeOf[msg.sender]);
    }

    function unstake(uint256 amount) external nonReentrant {
        if (amount == 0) revert ZeroAmount();
        if (seatedCase[msg.sender] != 0) revert StakeLocked();
        if (amount > stakeOf[msg.sender]) revert InsufficientStake();
        stakeOf[msg.sender] -= amount;
        stakesHeld -= amount;
        if (stakeOf[msg.sender] == 0) {
            judgeCount--;
            stakedSince[msg.sender] = 0;
        }
        token.safeTransfer(msg.sender, amount);
        emit Unstaked(msg.sender, amount, stakeOf[msg.sender]);
    }

    function withdraw() external nonReentrant {
        uint256 amount = balanceOf[msg.sender];
        if (amount == 0) revert NothingToWithdraw();
        balanceOf[msg.sender] = 0;
        totalBalances -= amount;
        token.safeTransfer(msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    /// @notice Stake a Judge must hold to sit on a case that decides `value` tokens.
    function requiredStakeFor(uint256 value) public view returns (uint256) {
        uint256 byValue = (value * stakeRateBps + 9_999) / 10_000;
        return byValue > stakeFloor ? byValue : stakeFloor;
    }

    // ----------------------------------------------------------------- cases

    /// @param value the amount the ruling decides (the milestone budget).
    /// @param excludedCaseId a previous case whose Judges may not sit again (0 = none).
    function openCase(
        uint256 campaignId,
        uint256 milestoneId,
        bytes32 evidenceHash,
        uint256 fee,
        uint256 value,
        uint256 excludedCaseId
    ) external returns (uint256 caseId) {
        if (msg.sender != escrow) revert NotEscrow();
        caseId = ++caseCount;
        Case storage c = _cases[caseId];
        c.campaignId = campaignId;
        c.milestoneId = milestoneId;
        c.evidenceHash = evidenceHash;
        c.fee = fee;
        c.excludedCaseId = excludedCaseId;
        c.requiredStake = requiredStakeFor(value);
        c.state = CaseState.OPEN;
        c.seedBlock = uint64(block.number);
        c.openedAt = uint64(block.timestamp);
        c.drawDeadline = c.openedAt + drawWindow;
        c.commitDeadline = c.drawDeadline + commitWindow;
        c.revealDeadline = c.commitDeadline + revealWindow;
        emit CaseOpened(
            caseId,
            campaignId,
            milestoneId,
            evidenceHash,
            excludedCaseId,
            c.requiredStake,
            c.drawDeadline
        );
    }

    /// @notice Records the case's seed while the chain still remembers the hash of the block
    ///         that opened it. Anyone may call, from the next block on. `claimSeat` does this
    ///         itself; calling it early matters on chains with fast blocks. A case whose seed
    ///         is never fixed seats nobody and ends VOID.
    function fixSeed(uint256 caseId) external {
        Case storage c = _cases[caseId];
        if (c.state != CaseState.OPEN) revert WrongCaseState();
        _fixSeed(caseId, c);
    }

    /// @notice Takes a seat with the caller's ticket. While the court is full, a lower ticket
    ///         displaces the highest one. The stake is locked for as long as the seat is held.
    function claimSeat(uint256 caseId) external {
        Case storage c = _cases[caseId];
        if (c.state != CaseState.OPEN) revert WrongCaseState();
        if (block.timestamp >= c.drawDeadline) revert DrawClosed();
        _fixSeed(caseId, c);

        if (seatedCase[msg.sender] != 0) revert AlreadySeated();
        if (stakeOf[msg.sender] < c.requiredStake) revert StakeTooLow();
        if (uint256(stakedSince[msg.sender]) + stakeMaturity > c.openedAt) revert StakeTooRecent();
        // Every earlier court on the same evidence: a void court before this one, and the
        // court under appeal.
        for (uint256 id = c.excludedCaseId; id != 0; id = _cases[id].excludedCaseId) {
            if (_seatOf(_cases[id], msg.sender) < 3) revert Conflicted();
        }
        if (IConflictSource(escrow).isConflicted(c.campaignId, msg.sender)) revert Conflicted();

        uint256 ticket = ticketOf(caseId, msg.sender);
        uint256 seat;
        if (c.seats < COURT_SIZE) {
            seat = c.seats++;
        } else {
            for (uint256 i = 1; i < COURT_SIZE; i++) {
                if (c.tickets[i] > c.tickets[seat]) seat = i;
            }
            if (ticket >= c.tickets[seat]) revert TicketTooHigh();
            seatedCase[c.judges[seat]] = 0;
            emit SeatLost(caseId, c.judges[seat]);
        }
        c.judges[seat] = msg.sender;
        c.tickets[seat] = ticket;
        seatedCase[msg.sender] = caseId;
        emit SeatClaimed(caseId, msg.sender, ticket);
    }

    function commit(uint256 caseId, bytes32 commitment) external {
        Case storage c = _cases[caseId];
        if (!isSeated(caseId)) revert CourtNotSeated();
        uint256 seat = _seatOf(c, msg.sender);
        if (seat == 3) revert NotSeated();
        if (block.timestamp >= c.commitDeadline) revert CommitClosed();
        if (c.commitments[seat] != bytes32(0)) revert AlreadyCommitted();
        if (commitment == bytes32(0)) revert EmptyCommitment();
        c.commitments[seat] = commitment;
        c.commits++;
        emit VoteCommitted(caseId, msg.sender);
    }

    /// @param reason The Judge's public reasoning, criterion by criterion. Logged, not stored.
    function reveal(uint256 caseId, Vote vote, bytes32 salt, string calldata reason) external {
        Case storage c = _cases[caseId];
        if (!isSeated(caseId)) revert CourtNotSeated();
        uint256 seat = _seatOf(c, msg.sender);
        if (seat == 3) revert NotSeated();
        if (c.commits < COURT_SIZE && block.timestamp < c.commitDeadline) revert RevealNotOpen();
        if (block.timestamp >= c.revealDeadline) revert RevealClosed();
        if (c.commitments[seat] == bytes32(0)) revert NothingCommitted();
        if (c.votes[seat] != Vote.NONE) revert AlreadyRevealed();
        if (vote == Vote.NONE) revert InvalidVote();
        if (bytes(reason).length == 0 || bytes(reason).length > MAX_REASON_BYTES) {
            revert InvalidReason();
        }
        if (hashVote(caseId, msg.sender, vote, salt) != c.commitments[seat]) {
            revert CommitmentMismatch();
        }
        c.votes[seat] = vote;
        c.revealBlocks[seat] = uint64(block.number);
        c.reveals++;
        emit VoteRevealed(caseId, msg.sender, vote, reason);
    }

    /// @notice Closes a case and settles its Judges. Only the escrow calls this, from `settle`,
    ///         so a ruling and its effect on the campaign always happen in one transaction.
    ///         Pulls `feePaid` from the escrow.
    function close(uint256 caseId)
        external
        nonReentrant
        returns (Outcome outcome, uint256 feePaid)
    {
        if (msg.sender != escrow) revert NotEscrow();
        if (!canClose(caseId)) revert NotReadyToClose();
        Case storage c = _cases[caseId];

        if (c.seats < COURT_SIZE) {
            // No court formed: nobody took on a duty, so nobody is penalised.
            outcome = Outcome.VOID;
            for (uint256 i = 0; i < c.seats; i++) {
                seatedCase[c.judges[i]] = 0;
            }
        } else {
            uint256 pass;
            uint256 fail;
            for (uint256 i = 0; i < COURT_SIZE; i++) {
                if (c.votes[i] == Vote.PASS) pass++;
                else if (c.votes[i] == Vote.FAIL) fail++;
            }
            outcome = pass >= 2 ? Outcome.PASS : fail >= 2 ? Outcome.FAIL : Outcome.VOID;

            uint256 present = pass + fail;
            uint256 forfeited = (COURT_SIZE - present) * c.requiredStake;
            uint256 share = present == 0 ? 0 : forfeited / present;
            uint256 fee = outcome == Outcome.VOID ? 0 : c.fee;
            feePaid = fee * present;

            stakesHeld -= forfeited;
            sunk += forfeited - share * present;
            totalBalances += (share + fee) * present;

            for (uint256 i = 0; i < COURT_SIZE; i++) {
                address judge = c.judges[i];
                seatedCase[judge] = 0;
                if (c.votes[i] == Vote.NONE) {
                    stakeOf[judge] -= c.requiredStake;
                    if (stakeOf[judge] == 0) {
                        judgeCount--;
                        stakedSince[judge] = 0;
                    }
                    emit StakeForfeited(caseId, judge, c.requiredStake);
                } else {
                    balanceOf[judge] += share + fee;
                }
            }
        }

        c.state = CaseState.CLOSED;
        c.outcome = outcome;
        if (feePaid > 0) token.safeTransferFrom(escrow, address(this), feePaid);
        emit CaseClosed(caseId, outcome, feePaid);
    }

    // ----------------------------------------------------------------- views

    /// @notice True once the claim period is over with all three seats taken.
    function isSeated(uint256 caseId) public view returns (bool) {
        Case storage c = _cases[caseId];
        return
            c.state == CaseState.OPEN && c.seats == COURT_SIZE && block.timestamp >= c.drawDeadline;
    }

    function canClose(uint256 caseId) public view returns (bool) {
        Case storage c = _cases[caseId];
        if (c.state != CaseState.OPEN || block.timestamp < c.drawDeadline) return false;
        if (c.seats < COURT_SIZE) return true;
        return c.reveals == COURT_SIZE || block.timestamp >= c.revealDeadline;
    }

    /// @notice A Judge's ticket for a case; lower is better. Reverts until the seed is fixed.
    function ticketOf(uint256 caseId, address judge) public view returns (uint256) {
        bytes32 seed = _cases[caseId].seed;
        if (seed == bytes32(0)) revert SeedUnavailable();
        return uint256(keccak256(abi.encode(seed, judge)));
    }

    function hashVote(uint256 caseId, address judge, Vote vote, bytes32 salt)
        public
        view
        returns (bytes32)
    {
        return keccak256(abi.encode(block.chainid, address(this), caseId, judge, vote, salt));
    }

    function getCase(uint256 caseId) external view returns (Case memory) {
        return _cases[caseId];
    }

    // -------------------------------------------------------------- internal

    /// @return seat index 0..2, or 3 when `who` does not sit on the case.
    function _seatOf(Case storage c, address who) private view returns (uint256) {
        for (uint256 i = 0; i < c.seats; i++) {
            if (c.judges[i] == who) return i;
        }
        return 3;
    }

    function _fixSeed(uint256 caseId, Case storage c) private {
        if (c.seed != bytes32(0)) return;
        bytes32 blockHash = _hashOfBlock(c.seedBlock);
        if (blockHash == bytes32(0)) revert SeedUnavailable();
        c.seed = keccak256(abi.encode(blockHash, address(this), caseId));
        emit SeedFixed(caseId, c.seed);
    }

    function _hashOfBlock(uint256 number) private view returns (bytes32 result) {
        if (number >= block.number) return bytes32(0);
        result = blockhash(number);
        if (result == bytes32(0) && HISTORY.code.length > 0) {
            (bool ok, bytes memory data) = HISTORY.staticcall(abi.encode(number));
            if (ok && data.length == 32) result = abi.decode(data, (bytes32));
        }
    }
}
