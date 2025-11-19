// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {TickoLottery} from "./TickoLottery.sol";

/// @title TickoICO
/// @notice Trustless ICO contract for selling TICKO tokens at a fixed price
/// @dev Sells 1,000,000 TICKO at 2 USDT per token. Upon sellout, automatically
///      forwards all USDT to the lottery contract. No admin withdrawal functions.
contract TickoICO is ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ===========================
    // STATE VARIABLES
    // ===========================

    /// @notice TICKO token being sold
    IERC20 public immutable TICKO_TOKEN;

    /// @notice USDT token used for purchases
    IERC20 public immutable USDT;

    /// @notice Lottery contract that will receive ICO funds
    TickoLottery public immutable LOTTERY;

    /// @notice Total TICKO tokens allocated for ICO sale
    uint256 public constant TOTAL_ICO_ALLOCATION = 1_000_000 * 1e18;

    /// @notice Price per TICKO token in USDT (2 USDT, with 6 decimals)
    uint256 public constant PRICE_PER_TICKO = 2 * 1e6;

    /// @notice Total TICKO tokens sold
    uint256 public totalSold;

    /// @notice Whether the ICO has been finalized (funds sent to lottery)
    bool public finalized;

    // ===========================
    // EVENTS
    // ===========================

    event TokensPurchased(
        address indexed buyer,
        uint256 usdtAmount,
        uint256 tickoAmount
    );
    event ICOFinalized(uint256 totalUsdtRaised);

    // ===========================
    // ERRORS
    // ===========================

    error ICOAlreadyFinalized();
    error ICONotSoldOut();
    error InsufficientTickoAvailable();
    error InvalidPurchaseAmount();
    error ZeroAddress();

    // ===========================
    // CONSTRUCTOR
    // ===========================

    /// @notice Deploys the ICO contract
    /// @param _tickoToken TICKO token address
    /// @param _usdt USDT token address
    /// @param _lottery Lottery contract address
    /// @dev Deployer must transfer TOTAL_ICO_ALLOCATION TICKO to this contract
    constructor(
        address _tickoToken,
        address _usdt,
        address _lottery
    ) {
        if (_tickoToken == address(0)) revert ZeroAddress();
        if (_usdt == address(0)) revert ZeroAddress();
        if (_lottery == address(0)) revert ZeroAddress();

        TICKO_TOKEN = IERC20(_tickoToken);
        USDT = IERC20(_usdt);
        LOTTERY = TickoLottery(_lottery);
    }

    // ===========================
    // ICO FUNCTIONS
    // ===========================

    /// @notice Purchase TICKO tokens with USDT
    /// @param usdtAmount Amount of USDT to spend
    /// @dev Calculates TICKO amount based on fixed price, transfers tokens to buyer
    ///      Automatically finalizes ICO if this purchase sells out
    /// @dev IMPORTANT: Buyers must call tickoToken.delegate(yourAddress) to be eligible for holder rewards!
    function buyTicko(uint256 usdtAmount) external nonReentrant {
        if (finalized) revert ICOAlreadyFinalized();
        if (usdtAmount == 0) revert InvalidPurchaseAmount();

        // Calculate TICKO amount (adjust for decimal difference: USDT=6, TICKO=18)
        uint256 tickoAmount = (usdtAmount * 1e18) / PRICE_PER_TICKO;

        if (tickoAmount == 0) revert InvalidPurchaseAmount();

        // Check if enough TICKO is available
        uint256 remaining = TOTAL_ICO_ALLOCATION - totalSold;
        if (tickoAmount > remaining) revert InsufficientTickoAvailable();

        // Update state
        totalSold += tickoAmount;

        // Transfer USDT from buyer to this contract
        USDT.safeTransferFrom(msg.sender, address(this), usdtAmount);

        // Transfer TICKO to buyer
        TICKO_TOKEN.safeTransfer(msg.sender, tickoAmount);

        emit TokensPurchased(msg.sender, usdtAmount, tickoAmount);

        // If ICO is sold out, automatically finalize
        if (totalSold == TOTAL_ICO_ALLOCATION) {
            _finalize();
        }
    }

    /// @notice Finalizes the ICO by sending all USDT to lottery contract
    /// @dev Can only be called once, when all TICKO tokens are sold
    ///      Automatically seeds the lottery jackpot with all raised funds
    function finalize() external nonReentrant {
        if (finalized) revert ICOAlreadyFinalized();
        if (totalSold < TOTAL_ICO_ALLOCATION) revert ICONotSoldOut();

        _finalize();
    }

    /// @notice Internal function to finalize ICO
    /// @dev Sends all USDT to lottery via seedPot(), making it the initial jackpot
    function _finalize() internal {
        finalized = true;

        uint256 totalUsdtRaised = USDT.balanceOf(address(this));

        // Approve lottery to spend USDT
        USDT.forceApprove(address(LOTTERY), totalUsdtRaised);

        // Seed the lottery jackpot with all ICO funds
        LOTTERY.seedPot(totalUsdtRaised);

        emit ICOFinalized(totalUsdtRaised);
    }

    // ===========================
    // VIEW FUNCTIONS
    // ===========================

    /// @notice Get remaining TICKO tokens available for purchase
    /// @return remaining Amount of TICKO tokens still available
    function remainingTicko() external view returns (uint256 remaining) {
        return TOTAL_ICO_ALLOCATION - totalSold;
    }

    /// @notice Get total USDT raised so far
    /// @return raised Total USDT raised (includes unsold if finalized)
    function totalRaised() external view returns (uint256 raised) {
        return (totalSold * PRICE_PER_TICKO) / 1e18;
    }

    /// @notice Calculate TICKO amount for a given USDT amount
    /// @param usdtAmount Amount of USDT
    /// @return tickoAmount Corresponding TICKO amount
    function calculateTickoAmount(uint256 usdtAmount)
        external
        pure
        returns (uint256 tickoAmount)
    {
        return (usdtAmount * 1e18) / PRICE_PER_TICKO;
    }

    /// @notice Calculate USDT cost for a given TICKO amount
    /// @param tickoAmount Amount of TICKO
    /// @return usdtAmount Corresponding USDT cost
    function calculateUsdtCost(uint256 tickoAmount)
        external
        pure
        returns (uint256 usdtAmount)
    {
        return (tickoAmount * PRICE_PER_TICKO) / 1e18;
    }

    /// @notice Get ICO status
    /// @return _totalSold Total TICKO sold
    /// @return _remaining TICKO remaining
    /// @return _finalized Whether ICO is finalized
    /// @return _percentSold Percentage sold (in basis points, 10000 = 100%)
    function getIcoStatus()
        external
        view
        returns (
            uint256 _totalSold,
            uint256 _remaining,
            bool _finalized,
            uint256 _percentSold
        )
    {
        uint256 remaining = TOTAL_ICO_ALLOCATION - totalSold;
        uint256 percentSold = (totalSold * 10000) / TOTAL_ICO_ALLOCATION;

        return (totalSold, remaining, finalized, percentSold);
    }
}
