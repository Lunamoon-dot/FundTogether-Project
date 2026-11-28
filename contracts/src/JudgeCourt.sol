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
/// @notice Judge pool, random three-Judge courts, commit-reveal voting, fees and bonds.
///         See docs/SPEC.md section 4.3 and 4.4. Only the escrow opens and closes cases.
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
        DRAWING,
        SEATED,
        CLOSED
    }

    struct Case {
        uint256 campaignId;
        uint256 milestoneId;
        bytes32 evidenceHash;
        uint256 fee;
        uint256 excludedCaseId;
        CaseState state;
        Outcome outcome;
        uint64 drawDeadline;
        uint64 commitDeadline;
        uint64 revealDeadline;
        uint8 commits;
        uint8 reveals;
        address[3] judges;
        bytes32[3] commitments;
        Vote[3] votes;
    }

    uint256 public constant COURT_SIZE = 3;
    uint256 public constant DRAW_TRIES = 48;

    IERC20 public immutable token;
    address public immutable escrow;
    uint256 public immutable judgeBond;
    uint64 public immutable drawWindow;
    uint64 public immutable commitWindow;
    uint64 public immutable revealWindow;

    uint256 public caseCount;
    mapping(uint256 => Case) private _cases;

    address[] private _pool;
    mapping(address => uint256) private _poolSlot; // index + 1; 0 = not in the pool
    mapping(address => uint256) public seatedCase; // 0 = not seated

    mapping(address => uint256) public balanceOf; // fees and bond shares waiting to be withdrawn
    uint256 public totalBalances;
    uint256 public bondsHeld; // bonds of Judges in the pool or seated
    uint256 public sunk; // forfeited bonds nobody can claim

    event JudgeJoined(address indexed judge);
    event JudgeLeft(address indexed judge);
    event CaseOpened(
        uint256 indexed caseId,
        uint256 indexed campaignId,
        uint256 milestoneId,
        bytes32 evidenceHash,
        uint256 excludedCaseId,
        uint64 drawDeadline
    );
    event CourtDrawn(
        uint256 indexed caseId, address[3] judges, uint64 commitDeadline, uint64 revealDeadline
    );
    event VoteCommitted(uint256 indexed caseId, address indexed judge);
    event VoteRevealed(uint256 indexed caseId, address indexed judge, Vote vote);
    event BondForfeited(uint256 indexed caseId, address indexed judge, uint256 amount);
    event CaseClosed(uint256 indexed caseId, Outcome outcome, uint256 feePaid);
    event Withdrawn(address indexed account, uint256 amount);

    error NotEscrow();
    error AlreadyJudge();
    error NotInPool();
    error WrongCaseState();
    error DrawClosed();
    error NotEnoughEligibleJudges();
    error NotSeated();
    error CommitClosed();
    error AlreadyCommitted();
    error EmptyCommitment();
    error RevealNotOpen();
    error RevealClosed();
    error AlreadyRevealed();
    error NothingCommitted();
    error InvalidVote();
    error CommitmentMismatch();
    error NotReadyToClose();
    error NothingToWithdraw();

    constructor(
        IERC20 token_,
        uint256 judgeBond_,
        uint64 drawWindow_,
        uint64 commitWindow_,
        uint64 revealWindow_
    ) {
        require(judgeBond_ > 0 && drawWindow_ > 0 && commitWindow_ > 0 && revealWindow_ > 0);
        token = token_;
        escrow = msg.sender;
        judgeBond = judgeBond_;
        drawWindow = drawWindow_;
        commitWindow = commitWindow_;
        revealWindow = revealWindow_;
    }

    // ------------------------------------------------------------------ pool

    function join() external nonReentrant {
        if (_poolSlot[msg.sender] != 0 || seatedCase[msg.sender] != 0) revert AlreadyJudge();
        bondsHeld += judgeBond;
        _addToPool(msg.sender);
        token.safeTransferFrom(msg.sender, address(this), judgeBond);
        emit JudgeJoined(msg.sender);
    }

    function leave() external nonReentrant {
        if (_poolSlot[msg.sender] == 0) revert NotInPool();
        _removeFromPool(msg.sender);
        bondsHeld -= judgeBond;
        token.safeTransfer(msg.sender, judgeBond);
        emit JudgeLeft(msg.sender);
    }

    function withdraw() external nonReentrant {
        uint256 amount = balanceOf[msg.sender];
        if (amount == 0) revert NothingToWithdraw();
        balanceOf[msg.sender] = 0;
        totalBalances -= amount;
        token.safeTransfer(msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    // ----------------------------------------------------------------- cases

    /// @param excludedCaseId a previous case whose Judges may not sit again (0 = none).
    function openCase(
        uint256 campaignId,
        uint256 milestoneId,
        bytes32 evidenceHash,
        uint256 fee,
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
        c.state = CaseState.DRAWING;
        c.drawDeadline = uint64(block.timestamp) + drawWindow;
        emit CaseOpened(
            caseId, campaignId, milestoneId, evidenceHash, excludedCaseId, c.drawDeadline
        );
    }

    /// @notice Seats three distinct eligible Judges picked uniformly from the pool. Anyone may
    ///         call. Reverts without changing state when three cannot be found; call again in a
    ///         later block. Randomness is block data: suitable for a local chain only.
    function draw(uint256 caseId) external {
        Case storage c = _cases[caseId];
        if (c.state != CaseState.DRAWING) revert WrongCaseState();
        if (block.timestamp >= c.drawDeadline) revert DrawClosed();

        uint256 size = _pool.length;
        if (size < COURT_SIZE) revert NotEnoughEligibleJudges();
        bytes32 seed =
            keccak256(abi.encode(block.prevrandao, blockhash(block.number - 1), caseId, size));

        address[3] memory picked;
        uint256 found;
        for (uint256 i = 0; i < DRAW_TRIES && found < COURT_SIZE; i++) {
            address candidate = _pool[uint256(keccak256(abi.encode(seed, i))) % size];
            if (candidate == picked[0] || candidate == picked[1]) continue;
            if (c.excludedCaseId != 0 && _seatOf(_cases[c.excludedCaseId], candidate) < 3) {
                continue;
            }
            if (IConflictSource(escrow).isConflicted(c.campaignId, candidate)) continue;
            picked[found++] = candidate;
        }
        if (found < COURT_SIZE) revert NotEnoughEligibleJudges();

        for (uint256 i = 0; i < COURT_SIZE; i++) {
            _removeFromPool(picked[i]);
            seatedCase[picked[i]] = caseId;
        }
        c.judges = picked;
        c.state = CaseState.SEATED;
        c.commitDeadline = uint64(block.timestamp) + commitWindow;
        c.revealDeadline = c.commitDeadline + revealWindow;
        emit CourtDrawn(caseId, picked, c.commitDeadline, c.revealDeadline);
    }

    function commit(uint256 caseId, bytes32 commitment) external {
        Case storage c = _cases[caseId];
        if (c.state != CaseState.SEATED) revert WrongCaseState();
        uint256 seat = _seatOf(c, msg.sender);
        if (seat == 3) revert NotSeated();
        if (block.timestamp >= c.commitDeadline) revert CommitClosed();
        if (c.commitments[seat] != bytes32(0)) revert AlreadyCommitted();
        if (commitment == bytes32(0)) revert EmptyCommitment();
        c.commitments[seat] = commitment;
        c.commits++;
        emit VoteCommitted(caseId, msg.sender);
    }

    function reveal(uint256 caseId, Vote vote, bytes32 salt) external {
        Case storage c = _cases[caseId];
        if (c.state != CaseState.SEATED) revert WrongCaseState();
        uint256 seat = _seatOf(c, msg.sender);
        if (seat == 3) revert NotSeated();
        if (c.commits < COURT_SIZE && block.timestamp < c.commitDeadline) revert RevealNotOpen();
        if (block.timestamp >= c.revealDeadline) revert RevealClosed();
        if (c.commitments[seat] == bytes32(0)) revert NothingCommitted();
        if (c.votes[seat] != Vote.NONE) revert AlreadyRevealed();
        if (vote == Vote.NONE) revert InvalidVote();
        if (hashVote(caseId, msg.sender, vote, salt) != c.commitments[seat]) {
            revert CommitmentMismatch();
        }
        c.votes[seat] = vote;
        c.reveals++;
        emit VoteRevealed(caseId, msg.sender, vote);
    }

    /// @notice Closes a case and settles its Judges. Only the escrow calls this, from `settle`,
    ///         so a ruling and its effect on the campaign always happen in one transaction.
    ///         Pulls `feePaid` from the escrow.
    function close(uint256 caseId) external nonReentrant returns (Outcome outcome, uint256 feePaid) {
        if (msg.sender != escrow) revert NotEscrow();
        if (!canClose(caseId)) revert NotReadyToClose();
        Case storage c = _cases[caseId];

        if (c.state == CaseState.DRAWING) {
            outcome = Outcome.VOID;
        } else {
            uint256 pass;
            uint256 fail;
            for (uint256 i = 0; i < COURT_SIZE; i++) {
                if (c.votes[i] == Vote.PASS) pass++;
                else if (c.votes[i] == Vote.FAIL) fail++;
            }
            outcome = pass >= 2 ? Outcome.PASS : fail >= 2 ? Outcome.FAIL : Outcome.VOID;

            uint256 present = pass + fail;
            uint256 forfeited = (COURT_SIZE - present) * judgeBond;
            uint256 share = present == 0 ? 0 : forfeited / present;
            uint256 fee = outcome == Outcome.VOID ? 0 : c.fee;
            feePaid = fee * present;

            bondsHeld -= forfeited;
            sunk += forfeited - share * present;
            totalBalances += (share + fee) * present;

            for (uint256 i = 0; i < COURT_SIZE; i++) {
                address judge = c.judges[i];
                seatedCase[judge] = 0;
                if (c.votes[i] == Vote.NONE) {
                    emit BondForfeited(caseId, judge, judgeBond);
                } else {
                    balanceOf[judge] += share + fee;
                    _addToPool(judge);
                }
            }
        }

        c.state = CaseState.CLOSED;
        c.outcome = outcome;
        if (feePaid > 0) token.safeTransferFrom(escrow, address(this), feePaid);
        emit CaseClosed(caseId, outcome, feePaid);
    }

    // ----------------------------------------------------------------- views

    function canClose(uint256 caseId) public view returns (bool) {
        Case storage c = _cases[caseId];
        if (c.state == CaseState.DRAWING) return block.timestamp >= c.drawDeadline;
        if (c.state == CaseState.SEATED) {
            return c.reveals == COURT_SIZE || block.timestamp >= c.revealDeadline;
        }
        return false;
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

    function poolSize() external view returns (uint256) {
        return _pool.length;
    }

    function poolAt(uint256 index) external view returns (address) {
        return _pool[index];
    }

    function inPool(address judge) external view returns (bool) {
        return _poolSlot[judge] != 0;
    }

    // -------------------------------------------------------------- internal

    /// @return seat index 0..2, or 3 when `who` does not sit on the case.
    function _seatOf(Case storage c, address who) private view returns (uint256) {
        for (uint256 i = 0; i < COURT_SIZE; i++) {
            if (c.judges[i] == who) return i;
        }
        return 3;
    }

    function _addToPool(address judge) private {
        _pool.push(judge);
        _poolSlot[judge] = _pool.length;
    }

    function _removeFromPool(address judge) private {
        uint256 slot = _poolSlot[judge];
        address last = _pool[_pool.length - 1];
        _pool[slot - 1] = last;
        _poolSlot[last] = slot;
        _pool.pop();
        _poolSlot[judge] = 0;
    }
}
