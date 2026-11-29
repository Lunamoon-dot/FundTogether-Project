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
/// @notice Judge stakes, courts of two to seven Judges chosen by sortition, commit-reveal
///         voting, fees, and the stake a Judge loses when a larger court overturns a PASS.
///         See docs/SPEC.md sections 4.3 to 4.5. Only the escrow opens, closes and resolves cases.
///
///         Choosing a court: a case fixes who is eligible and how much stake it needs at the
///         moment it opens. Its seed is the hash of the block that opened it, which nobody
///         knows while that block is being built. Every eligible Judge then holds one ticket,
///         keccak(seed, judge); the lowest tickets claimed before the deadline sit. Up to two
///         more Judges sit as reserves: their votes count, in ticket order, in place of
///         seats that gave no vote.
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
        uint8 size; // votes this court counts: 2, 3, 5 or 7
        uint8 seats; // Judges seated, reserves included; kept in ticket order
        uint16 counted; // bit i set: the vote of seat i was counted in the ruling
        uint8 commits;
        uint8 reveals;
        bool held; // PASS voters' stake stays locked until the escrow resolves the case
        address[9] judges;
        uint256[9] tickets;
        bytes32[9] commitments;
        Vote[9] votes;
        uint64[9] revealBlocks; // where each seat's reasons were logged
    }

    uint256 public constant MAX_SEATS = 9;
    uint256 public constant RESERVES = 2;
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
    /// Stake behind PASS votes that can still be appealed. It cannot be withdrawn or reused.
    mapping(address => uint256) public lockedOf;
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
    event StakeSlashed(uint256 indexed caseId, address indexed judge, uint256 amount);
    event CaseResolved(uint256 indexed caseId, uint256 slashed);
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
    error InvalidSize();
    error NotHeld();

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
        if (amount > stakeOf[msg.sender] - lockedOf[msg.sender]) revert InsufficientStake();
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
    /// @param size seats: 3 or 5 for a first court, 2 for its extension, two more than the
    ///        first court for an appeal court.
    function openCase(
        uint256 campaignId,
        uint256 milestoneId,
        bytes32 evidenceHash,
        uint256 fee,
        uint256 value,
        uint256 excludedCaseId,
        uint8 size
    ) external returns (uint256 caseId) {
        if (msg.sender != escrow) revert NotEscrow();
        if (size != 2 && size != 3 && size != 5 && size != 7) revert InvalidSize();
        caseId = ++caseCount;
        Case storage c = _cases[caseId];
        c.campaignId = campaignId;
        c.milestoneId = milestoneId;
        c.evidenceHash = evidenceHash;
        c.fee = fee;
        c.excludedCaseId = excludedCaseId;
        c.requiredStake = requiredStakeFor(value);
        c.state = CaseState.OPEN;
        c.size = size;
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

    /// @notice Takes a seat with the caller's ticket. The `size` lowest tickets are the court;
    ///         the next two are reserves. While all are taken, a lower ticket displaces the
    ///         highest one. The stake is locked for as long as the seat is held.
    function claimSeat(uint256 caseId) external {
        Case storage c = _cases[caseId];
        if (c.state != CaseState.OPEN) revert WrongCaseState();
        if (block.timestamp >= c.drawDeadline) revert DrawClosed();
        _fixSeed(caseId, c);

        if (seatedCase[msg.sender] != 0) revert AlreadySeated();
        if (stakeOf[msg.sender] - lockedOf[msg.sender] < c.requiredStake) revert StakeTooLow();
        if (uint256(stakedSince[msg.sender]) + stakeMaturity > c.openedAt) revert StakeTooRecent();
        // Every earlier court on the same evidence: void courts, the first court, its
        // extension.
        for (uint256 id = c.excludedCaseId; id != 0; id = _cases[id].excludedCaseId) {
            if (_tookPart(_cases[id], msg.sender)) revert Conflicted();
        }
        if (IConflictSource(escrow).isConflicted(c.campaignId, msg.sender)) revert Conflicted();

        uint256 ticket = ticketOf(caseId, msg.sender);
        uint256 seat = c.seats;
        if (seat == uint256(c.size) + RESERVES) {
            seat--;
            if (ticket >= c.tickets[seat]) revert TicketTooHigh();
            seatedCase[c.judges[seat]] = 0;
            emit SeatLost(caseId, c.judges[seat]);
        } else {
            c.seats = uint8(seat + 1);
        }
        // Seats stay in ticket order: the first `size` are the court, the rest reserves.
        while (seat > 0 && c.tickets[seat - 1] > ticket) {
            c.judges[seat] = c.judges[seat - 1];
            c.tickets[seat] = c.tickets[seat - 1];
            seat--;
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
        if (seat == MAX_SEATS) revert NotSeated();
        if (block.timestamp >= c.commitDeadline) revert CommitClosed();
        if (c.commitments[seat] != bytes32(0)) revert AlreadyCommitted();
        if (commitment == bytes32(0)) revert EmptyCommitment();
        c.commitments[seat] = commitment;
        c.commits++;
        emit VoteCommitted(caseId, msg.sender);
    }

    /// @param reason The Judge's public reasoning, criterion by criterion. Logged, not stored.
    ///        Its hash is part of the commitment, so it was written before any vote was known.
    function reveal(uint256 caseId, Vote vote, bytes32 salt, string calldata reason) external {
        Case storage c = _cases[caseId];
        if (!isSeated(caseId)) revert CourtNotSeated();
        uint256 seat = _seatOf(c, msg.sender);
        if (seat == MAX_SEATS) revert NotSeated();
        if (c.commits < c.seats && block.timestamp < c.commitDeadline) revert RevealNotOpen();
        if (block.timestamp >= c.revealDeadline) revert RevealClosed();
        if (c.commitments[seat] == bytes32(0)) revert NothingCommitted();
        if (c.votes[seat] != Vote.NONE) revert AlreadyRevealed();
        if (vote == Vote.NONE) revert InvalidVote();
        if (bytes(reason).length == 0 || bytes(reason).length > MAX_REASON_BYTES) {
            revert InvalidReason();
        }
        if (
            hashVote(caseId, msg.sender, vote, salt, keccak256(bytes(reason)))
                != c.commitments[seat]
        ) {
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
    /// @param hold keep the stake behind PASS votes locked when the outcome is PASS, until
    ///        `resolve`. Used for rulings that can still be appealed.
    ///        Also returns the number of PASS votes, so the escrow can tell a split PASS apart.
    function close(uint256 caseId, bool hold)
        external
        nonReentrant
        returns (Outcome outcome, uint256 feePaid, uint256 pass)
    {
        if (msg.sender != escrow) revert NotEscrow();
        if (!canClose(caseId)) revert NotReadyToClose();
        Case storage c = _cases[caseId];

        if (c.seats < c.size) {
            // No court formed: nobody took on a duty, so nobody is penalised.
            outcome = Outcome.VOID;
            for (uint256 i = 0; i < c.seats; i++) {
                seatedCase[c.judges[i]] = 0;
            }
        } else {
            // The first `size` votes in ticket order count: a reserve's vote takes the place
            // of a seat that gave none.
            uint256 fail;
            uint256 mask;
            for (uint256 i = 0; i < c.seats && pass + fail < c.size; i++) {
                if (c.votes[i] == Vote.NONE) continue;
                mask |= 1 << i;
                if (c.votes[i] == Vote.PASS) pass++;
                else fail++;
            }
            uint256 quorum = (uint256(c.size) + 1) / 2;
            outcome = pass >= quorum ? Outcome.PASS : fail >= quorum ? Outcome.FAIL : Outcome.VOID;
            c.counted = uint16(mask);
            c.held = hold && outcome == Outcome.PASS;
            feePaid = _settleSeats(caseId, c, pass + fail, outcome == Outcome.VOID ? 0 : c.fee);
        }

        c.state = CaseState.CLOSED;
        c.outcome = outcome;
        if (feePaid > 0) token.safeTransferFrom(escrow, address(this), feePaid);
        emit CaseClosed(caseId, outcome, feePaid);
    }

    /// Pays each Judge whose vote counted `fee` plus an equal share of the forfeited stake, and
    /// locks the stake behind counted PASS votes when the case is held. A seat of the court
    /// that did not reveal forfeits its stake; so does a reserve that committed and did not
    /// reveal, since it could otherwise wait to see the other votes. A reserve that never
    /// committed owed nothing, and one whose vote was not needed is neither paid nor penalised.
    function _settleSeats(uint256 caseId, Case storage c, uint256 present, uint256 fee)
        private
        returns (uint256 feePaid)
    {
        uint256 required = c.requiredStake;
        uint256 forfeited;
        for (uint256 i = 0; i < c.seats; i++) {
            if (_defaulted(c, i)) forfeited += required;
        }
        uint256 gain = (present == 0 ? 0 : forfeited / present) + fee;
        feePaid = fee * present;

        stakesHeld -= forfeited;
        sunk += forfeited + feePaid - gain * present;
        totalBalances += gain * present;

        bool held = c.held;
        uint256 mask = c.counted;
        for (uint256 i = 0; i < c.seats; i++) {
            address judge = c.judges[i];
            seatedCase[judge] = 0;
            if (_defaulted(c, i)) {
                stakeOf[judge] -= required;
                if (stakeOf[judge] == 0) {
                    judgeCount--;
                    stakedSince[judge] = 0;
                }
                emit StakeForfeited(caseId, judge, required);
            } else if (mask & (1 << i) != 0) {
                balanceOf[judge] += gain;
                if (held && c.votes[i] == Vote.PASS) lockedOf[judge] += required;
            }
        }
    }

    /// @notice Ends the hold on a PASS ruling. With `slashBps` zero the ruling stood and the
    ///         stake is simply unlocked. Otherwise a larger court overturned it, and every Judge
    ///         who voted PASS loses that share of the case's required stake; the total goes to
    ///         the escrow, which shares it between the appellant and the campaign.
    function resolve(uint256 caseId, uint256 slashBps)
        external
        nonReentrant
        returns (uint256 slashed)
    {
        if (msg.sender != escrow) revert NotEscrow();
        Case storage c = _cases[caseId];
        if (!c.held) revert NotHeld();
        c.held = false;
        uint256 cut = c.requiredStake * slashBps / 10_000;
        for (uint256 i = 0; i < c.seats; i++) {
            if (c.votes[i] != Vote.PASS || c.counted & (1 << i) == 0) continue;
            address judge = c.judges[i];
            lockedOf[judge] -= c.requiredStake;
            if (cut == 0) continue;
            stakeOf[judge] -= cut;
            slashed += cut;
            if (stakeOf[judge] == 0) {
                judgeCount--;
                stakedSince[judge] = 0;
            }
            emit StakeSlashed(caseId, judge, cut);
        }
        if (slashed > 0) {
            stakesHeld -= slashed;
            token.safeTransfer(escrow, slashed);
        }
        emit CaseResolved(caseId, slashed);
    }

    // ----------------------------------------------------------------- views

    /// @notice True once the claim period is over with every seat of the court taken.
    function isSeated(uint256 caseId) public view returns (bool) {
        Case storage c = _cases[caseId];
        return c.state == CaseState.OPEN && c.seats >= c.size && block.timestamp >= c.drawDeadline;
    }

    function canClose(uint256 caseId) public view returns (bool) {
        Case storage c = _cases[caseId];
        if (c.state != CaseState.OPEN || block.timestamp < c.drawDeadline) return false;
        if (c.seats < c.size) return true;
        if (block.timestamp >= c.revealDeadline) return true;
        // Early: everyone who committed has revealed, and nobody else can still commit.
        return
            c.reveals == c.commits && (c.commits == c.seats || block.timestamp >= c.commitDeadline);
    }

    /// @notice A Judge's ticket for a case; lower is better. Reverts until the seed is fixed.
    function ticketOf(uint256 caseId, address judge) public view returns (uint256) {
        bytes32 seed = _cases[caseId].seed;
        if (seed == bytes32(0)) revert SeedUnavailable();
        return uint256(keccak256(abi.encode(seed, judge)));
    }

    /// @param reasonHash keccak256 of the reason text that will be given at reveal.
    function hashVote(uint256 caseId, address judge, Vote vote, bytes32 salt, bytes32 reasonHash)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(block.chainid, address(this), caseId, judge, vote, salt, reasonHash)
        );
    }

    function getCase(uint256 caseId) external view returns (Case memory) {
        return _cases[caseId];
    }

    // -------------------------------------------------------------- internal

    /// @return seat index, or MAX_SEATS when `who` does not sit on the case.
    function _seatOf(Case storage c, address who) private view returns (uint256) {
        for (uint256 i = 0; i < c.seats; i++) {
            if (c.judges[i] == who) return i;
        }
        return MAX_SEATS;
    }

    /// A seat of the court, or a reserve that committed: someone who has taken a position on
    /// the evidence and may not sit on a later court that reviews it.
    function _tookPart(Case storage c, address who) private view returns (bool) {
        uint256 seat = _seatOf(c, who);
        return seat < c.size || (seat < MAX_SEATS && c.commitments[seat] != bytes32(0));
    }

    /// A seat that owed a vote and gave none.
    function _defaulted(Case storage c, uint256 seat) private view returns (bool) {
        return c.votes[seat] == Vote.NONE && (seat < c.size || c.commitments[seat] != bytes32(0));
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
