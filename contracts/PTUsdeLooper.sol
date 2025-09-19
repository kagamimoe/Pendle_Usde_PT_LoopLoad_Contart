// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {IERC20} from "./interfaces/IERC20.sol";
import {IAaveV3Pool, IFlashLoanSimpleReceiver} from "./interfaces/IAaveV3Pool.sol";
import {IPendleRouter} from "./interfaces/IPendleRouter.sol";
import {SafeTransfer} from "./utils/SafeTransfer.sol";

/// @title PT-USDe Looping with Flash Loan (MVP)
/// @notice Automates: flash loan -> mint PT/YT -> supply PT to Aave -> borrow USDe -> repay flash loan.
///         First implementation focuses on single-cycle using Aave V3 simple flash loan.
contract PTUsdeLooper is IFlashLoanSimpleReceiver {
    using SafeTransfer for address;

    // --- Errors ---
    error NotOwner();
    error Paused();
    error InvalidParam();
    error NotAllowedPT();
    error FlashloanInitiatorMismatch();

    // --- Events ---
    event OwnerUpdated(address indexed owner);
    event PausedSet(bool paused);
    event ConfigUpdated(uint8 maxLoops, uint16 maxLtvBps, uint16 borrowSafetyBps);
    event PTAllowlistSet(address indexed pt, bool allowed);
    event LoopExecuted(address indexed user, address pt, uint256 principal, uint256 flashAmount, uint256 premium);

    // --- Access & State ---
    address public owner;
    bool public paused;

    address public immutable USDE;
    IAaveV3Pool public immutable aavePool;
    IPendleRouter public immutable pendleRouter;

    // Config
    uint8 public maxLoops = 10; // per requirements
    uint16 public maxLtvBps = 9000; // 90%
    uint16 public borrowSafetyBps = 9500; // 95% of available borrows per loop

    mapping(address => bool) public allowedPT; // PT token allowlist

    // Rate mode constants (Aave V3)
    uint256 private constant INTEREST_RATE_MODE_VARIABLE = 2;

    // Context packed for flashloan callback
    struct LoopContext {
        address user;
        address pt;
        address sy;
        uint256 principal;
        uint8 loops; // currently informational; single-cycle MVP
        uint16 ltvBps;
    }

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert Paused();
        _;
    }

    constructor(address _usde, address _aavePool, address _pendleRouter) {
        owner = msg.sender;
        USDE = _usde;
        aavePool = IAaveV3Pool(_aavePool);
        pendleRouter = IPendleRouter(_pendleRouter);
        emit OwnerUpdated(msg.sender);
    }

    // --- Admin ---
    function setOwner(address newOwner) external onlyOwner {
        require(newOwner != address(0), "zero");
        owner = newOwner;
        emit OwnerUpdated(newOwner);
    }

    function setPaused(bool _paused) external onlyOwner {
        paused = _paused;
        emit PausedSet(_paused);
    }

    function setConfig(uint8 _maxLoops, uint16 _maxLtvBps, uint16 _borrowSafetyBps) external onlyOwner {
        require(_maxLoops > 0 && _maxLoops <= 20, "loops");
        require(_maxLtvBps <= 9500, "ltv");
        require(_borrowSafetyBps > 0 && _borrowSafetyBps <= 9900, "safety");
        maxLoops = _maxLoops;
        maxLtvBps = _maxLtvBps;
        borrowSafetyBps = _borrowSafetyBps;
        emit ConfigUpdated(maxLoops, maxLtvBps, borrowSafetyBps);
    }

    function setPTAllowlist(address pt, bool allowed) external onlyOwner {
        allowedPT[pt] = allowed;
        emit PTAllowlistSet(pt, allowed);
    }

    // --- User entrypoint ---
    /// @param principal Amount of USDe provided by user
    /// @param loops Desired loop count (MVP supports 1 effective cycle; param validated for future use)
    /// @param ltvBps Target LTV in basis points (<= maxLtvBps)
    /// @param pt The PT token to mint & supply
    /// @param sy The SY token for the PT market on Pendle
    function loopWithFlashLoan(
        uint256 principal,
        uint8 loops,
        uint16 ltvBps,
        address pt,
        address sy
    ) external whenNotPaused {
        if (principal == 0 || loops == 0 || loops > maxLoops || ltvBps == 0 || ltvBps > maxLtvBps) revert InvalidParam();
        if (!allowedPT[pt]) revert NotAllowedPT();

        // Pull principal from user
        USDE.safeTransferFrom(msg.sender, address(this), principal);

        // Compute a conservative flash amount for MVP: borrow up to target leverage for a single cycle
        // Placeholder heuristic: flashAmount = principal * ltvBps / 1e4
        uint256 flashAmount = (principal * uint256(ltvBps)) / 10_000;

        // Encode context for callback
        bytes memory params = abi.encode(LoopContext({
            user: msg.sender,
            pt: pt,
            sy: sy,
            principal: principal,
            loops: loops,
            ltvBps: ltvBps
        }));

        // Initiate Aave v3 simple flash loan
        aavePool.flashLoanSimple(address(this), USDE, flashAmount, params, 0);
    }

    // --- Aave flashloan callback ---
    function executeOperation(
        address asset,
        uint256 amount,
        uint256 premium,
        address initiator,
        bytes calldata params
    ) external override returns (bool) {
        // Validate initiator & asset
        if (initiator != address(this)) revert FlashloanInitiatorMismatch();
        require(asset == USDE, "asset");

        LoopContext memory ctx = abi.decode(params, (LoopContext));

        // Total USDe available initially: user principal + flash amount
        uint256 usdeBal = IERC20(USDE).balanceOf(address(this));

        // 1) Mint PT & YT with all available USDe (receiver: contract for PT, user for YT)
        IERC20(USDE).approve(address(pendleRouter), usdeBal);
        (uint256 ptMinted, ) = pendleRouter.mintPtAndYt(
            ctx.sy,
            USDE,
            usdeBal,
            0,
            0,
            address(this),
            ctx.user
        );

        // 2) Supply PT to Aave as collateral on behalf of user (user owns aTokens & risk)
        IERC20(ctx.pt).approve(address(aavePool), ptMinted);
        aavePool.supply(ctx.pt, ptMinted, ctx.user, 0);

        // 3) Perform (loops-1) internal leverage cycles using available borrow capacity
        uint8 extraLoops = ctx.loops > 0 ? (ctx.loops - 1) : 0;
        for (uint8 i = 0; i < extraLoops; i++) {
            (
                ,
                ,
                uint256 availableBorrowsBase,
                ,
                ,
                
            ) = aavePool.getUserAccountData(ctx.user);

            // Borrow with safety buffer; assume USDe ~ base currency
            uint256 toBorrow = (availableBorrowsBase * uint256(borrowSafetyBps)) / 10_000;
            if (toBorrow == 0) break;

            aavePool.borrow(USDE, toBorrow, INTEREST_RATE_MODE_VARIABLE, 0, ctx.user);

            // Use borrowed USDe (received by this contract) to mint more PT/YT
            IERC20(USDE).approve(address(pendleRouter), toBorrow);
            (uint256 pt2, ) = pendleRouter.mintPtAndYt(
                ctx.sy,
                USDE,
                toBorrow,
                0,
                0,
                address(this),
                ctx.user
            );
            IERC20(ctx.pt).approve(address(aavePool), pt2);
            aavePool.supply(ctx.pt, pt2, ctx.user, 0);
        }

        // 4) Borrow USDe to repay flash loan (amount + premium), on behalf of user; funds are sent to this contract
        uint256 repayAmt = amount + premium;
        (
            ,
            ,
            uint256 available,
            ,
            ,
            
        ) = aavePool.getUserAccountData(ctx.user);
        require(available >= repayAmt, "insufficient-borrow-cap");
        aavePool.borrow(USDE, repayAmt, INTEREST_RATE_MODE_VARIABLE, 0, ctx.user);

        // 5) Approve and repay flash loan to Pool
        USDE.safeApprove(msg.sender, repayAmt);

        emit LoopExecuted(ctx.user, ctx.pt, ctx.principal, amount, premium);
        return true;
    }
}
