// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IPyth} from "@pythnetwork/pyth-sdk-solidity/IPyth.sol";
import {PythStructs} from "@pythnetwork/pyth-sdk-solidity/PythStructs.sol";

/// @title TickoPresale
/// @notice Presale contract for selling TICKO tokens with dual-currency support (ETH and USDT)
/// @dev Supports purchases in ETH and USDT with dynamic USDT pricing via Pyth price feeds
///      Tokens are claimable only when presale is sold out or manually ended by admin
contract TickoPresale is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    // ===========================
    // STATE VARIABLES
    // ===========================

    /// @notice TICKO token being sold
    IERC20 public immutable TICKO_TOKEN;

    /// @notice USDT token used for purchases
    IERC20 public immutable USDT;

    /// @notice Pyth Network oracle for ETH/USD price feed
    IPyth public immutable pyth;

    /// @notice Pyth price feed ID for ETH/USD
    bytes32 public immutable ethUsdPriceFeedId;

    /// @notice Maximum acceptable confidence interval for ETH price (in Pyth format)
    /// @dev If confidence is too high, price is unreliable. $10 = 1e9 (with expo -8)
    uint64 public constant MAX_CONFIDENCE_INTERVAL = 1e9;

    /// @notice Total TICKO tokens allocated for presale
    uint256 public constant TOTAL_PRESALE_ALLOCATION = 10_000_000 * 1e18;

    /// @notice Price per TICKO token in ETH (0.0005 ETH, with 18 decimals)
    uint256 public constant PRICE_PER_TICKO_ETH = 0.0005 * 1e18;

    /// @notice Maximum reasonable USDT price per TICKO (sanity check: $10,000)
    uint256 public constant MAX_USDT_PRICE = 10000 * 1e6;

    /// @notice Total TICKO tokens sold
    uint256 public totalSold;

    /// @notice Whether the presale has been ended
    bool public presaleEnded;

    /// @notice Mapping of user address to their purchased TICKO amount
    mapping(address => uint256) public purchasedAmount;

    /// @notice Mapping of user address to whether they have claimed
    mapping(address => bool) public hasClaimed;

    // ===========================
    // EVENTS
    // ===========================

    event TokensPurchasedWithETH(
        address indexed buyer,
        uint256 ethAmount,
        uint256 tickoAmount
    );

    event TokensPurchasedWithUSDT(
        address indexed buyer,
        uint256 usdtAmount,
        uint256 tickoAmount
    );

    event TokensClaimed(address indexed buyer, uint256 tickoAmount);
    event PresaleEnded(uint256 totalSold, uint256 totalEthRaised, uint256 totalUsdtRaised);
    event FundsWithdrawn(address indexed admin, uint256 ethAmount, uint256 usdtAmount);

    // ===========================
    // ERRORS
    // ===========================

    error PresaleAlreadyEnded();
    error PresaleNotEnded();
    error PresaleNotSoldOut();
    error InsufficientTickoAvailable();
    error InvalidPurchaseAmount();
    error NothingToClaim();
    error AlreadyClaimed();
    error PriceConfidenceTooLow();
    error ZeroAddress();

    // ===========================
    // CONSTRUCTOR
    // ===========================

    /// @notice Deploys the presale contract
    /// @param _tickoToken TICKO token address
    /// @param _usdt USDT token address
    /// @param _pyth Pyth Network oracle address
    /// @param _ethUsdPriceFeedId Pyth price feed ID for ETH/USD
    /// @dev Deployer must transfer TOTAL_PRESALE_ALLOCATION TICKO to this contract
    constructor(
        address _tickoToken,
        address _usdt,
        address _pyth,
        bytes32 _ethUsdPriceFeedId
    ) Ownable(msg.sender) {
        if (_tickoToken == address(0)) revert ZeroAddress();
        if (_usdt == address(0)) revert ZeroAddress();
        if (_pyth == address(0)) revert ZeroAddress();

        TICKO_TOKEN = IERC20(_tickoToken);
        USDT = IERC20(_usdt);
        pyth = IPyth(_pyth);
        ethUsdPriceFeedId = _ethUsdPriceFeedId;
    }

    // ===========================
    // PRESALE FUNCTIONS
    // ===========================

    /// @notice Purchase TICKO tokens with ETH
    /// @dev Calculates TICKO amount based on fixed ETH price (0.0005 ETH per TICKO)
    ///      Tokens are recorded but not transferred until claim
    function buyWithETH() external payable nonReentrant {
        if (presaleEnded) revert PresaleAlreadyEnded();
        if (msg.value == 0) revert InvalidPurchaseAmount();

        // Calculate TICKO amount (1 TICKO = 0.0005 ETH)
        uint256 tickoAmount = (msg.value * 1e18) / PRICE_PER_TICKO_ETH;

        if (tickoAmount == 0) revert InvalidPurchaseAmount();

        // Check if enough TICKO is available
        uint256 remaining = TOTAL_PRESALE_ALLOCATION - totalSold;
        if (tickoAmount > remaining) revert InsufficientTickoAvailable();

        // Update state
        totalSold += tickoAmount;
        purchasedAmount[msg.sender] += tickoAmount;

        emit TokensPurchasedWithETH(msg.sender, msg.value, tickoAmount);

        // If presale is sold out, automatically end
        if (totalSold == TOTAL_PRESALE_ALLOCATION) {
            _endPresale();
        }
    }

    /// @notice Purchase TICKO tokens with USDT
    /// @param usdtAmount Amount of USDT to spend
    /// @param priceUpdateData Pyth price update data for ETH/USD feed
    /// @dev Calculates TICKO amount based on dynamic USDT price (derived from ETH price)
    ///      USDT price per TICKO = 0.0005 ETH * ETH/USD price
    ///      Tokens are recorded but not transferred until claim
    function buyWithUSDT(uint256 usdtAmount, bytes[] calldata priceUpdateData)
        external
        payable
        nonReentrant
    {
        if (presaleEnded) revert PresaleAlreadyEnded();
        if (usdtAmount == 0) revert InvalidPurchaseAmount();

        // Update Pyth price feed (msg.value pays for update fee)
        uint256 updateFee = pyth.getUpdateFee(priceUpdateData);
        pyth.updatePriceFeeds{value: updateFee}(priceUpdateData);

        // Get current ETH/USD price from Pyth
        PythStructs.Price memory ethUsdPrice = pyth.getPriceNoOlderThan(
            ethUsdPriceFeedId,
            60 // Price must be no older than 60 seconds
        );

        // Validate price confidence interval
        // High confidence interval means price is unreliable
        if (ethUsdPrice.conf > MAX_CONFIDENCE_INTERVAL) {
            revert PriceConfidenceTooLow();
        }

        // Calculate USDT price per TICKO
        // PRICE_PER_TICKO_ETH = 0.0005 ETH (18 decimals)
        // ethUsdPrice.price is in USD with ethUsdPrice.expo (typically -8)
        // USDT has 6 decimals

        // Convert ETH price to USDT price per TICKO
        // Example: If ETH = $3000, then 0.0005 ETH = $1.50 per TICKO
        uint256 usdtPricePerTicko = _calculateUsdtPrice(ethUsdPrice);

        // Calculate TICKO amount
        uint256 tickoAmount = (usdtAmount * 1e18) / usdtPricePerTicko;

        if (tickoAmount == 0) revert InvalidPurchaseAmount();

        // Check if enough TICKO is available
        uint256 remaining = TOTAL_PRESALE_ALLOCATION - totalSold;
        if (tickoAmount > remaining) revert InsufficientTickoAvailable();

        // Update state
        totalSold += tickoAmount;
        purchasedAmount[msg.sender] += tickoAmount;

        // Transfer USDT from buyer to this contract
        USDT.safeTransferFrom(msg.sender, address(this), usdtAmount);

        emit TokensPurchasedWithUSDT(msg.sender, usdtAmount, tickoAmount);

        // Refund excess ETH (if any) used for price update
        if (msg.value > updateFee) {
            (bool success, ) = msg.sender.call{value: msg.value - updateFee}("");
            require(success, "ETH refund failed");
        }

        // If presale is sold out, automatically end
        if (totalSold == TOTAL_PRESALE_ALLOCATION) {
            _endPresale();
        }
    }

    /// @notice Claim purchased TICKO tokens
    /// @dev Can only claim when presale has ended (sold out or manually ended by admin)
    function claimTokens() external nonReentrant {
        if (!presaleEnded) revert PresaleNotEnded();
        if (hasClaimed[msg.sender]) revert AlreadyClaimed();

        uint256 amount = purchasedAmount[msg.sender];
        if (amount == 0) revert NothingToClaim();

        // Mark as claimed
        hasClaimed[msg.sender] = true;

        // Transfer TICKO to buyer
        TICKO_TOKEN.safeTransfer(msg.sender, amount);

        emit TokensClaimed(msg.sender, amount);
    }

    // ===========================
    // ADMIN FUNCTIONS
    // ===========================

    /// @notice Manually end the presale (admin only)
    /// @dev Can be called even if not sold out
    function endPresale() external onlyOwner {
        if (presaleEnded) revert PresaleAlreadyEnded();
        _endPresale();
    }

    /// @notice Withdraw raised funds (ETH and USDT) to admin (only after presale ended)
    /// @dev Can only withdraw after presale has ended
    function withdrawFunds() external onlyOwner nonReentrant {
        if (!presaleEnded) revert PresaleNotEnded();

        uint256 ethBalance = address(this).balance;
        uint256 usdtBalance = USDT.balanceOf(address(this));

        if (ethBalance > 0) {
            (bool success, ) = owner().call{value: ethBalance}("");
            require(success, "ETH withdrawal failed");
        }

        if (usdtBalance > 0) {
            USDT.safeTransfer(owner(), usdtBalance);
        }

        emit FundsWithdrawn(owner(), ethBalance, usdtBalance);
    }

    /// @notice Emergency withdraw unsold TICKO tokens (admin only)
    /// @dev Can only withdraw unsold tokens after presale has ended
    function withdrawUnsoldTokens() external onlyOwner nonReentrant {
        if (!presaleEnded) revert PresaleNotEnded();

        uint256 unsold = TOTAL_PRESALE_ALLOCATION - totalSold;
        if (unsold > 0) {
            TICKO_TOKEN.safeTransfer(owner(), unsold);
        }
    }

    // ===========================
    // INTERNAL FUNCTIONS
    // ===========================

    /// @notice Internal function to end presale
    function _endPresale() internal {
        presaleEnded = true;

        uint256 totalEthRaised = address(this).balance;
        uint256 totalUsdtRaised = USDT.balanceOf(address(this));

        emit PresaleEnded(totalSold, totalEthRaised, totalUsdtRaised);
    }

    /// @notice Calculate USDT price per TICKO based on ETH/USD price
    /// @param ethUsdPrice Pyth price struct for ETH/USD
    /// @return USDT price per TICKO (with 6 decimals to match USDT)
    function _calculateUsdtPrice(PythStructs.Price memory ethUsdPrice)
        internal
        pure
        returns (uint256)
    {
        // PRICE_PER_TICKO_ETH = 0.0005 * 1e18 (0.0005 ETH in wei)
        // ethUsdPrice.price is the ETH price in USD with ethUsdPrice.expo (typically -8)
        // We need to return USDT price with 6 decimals

        // Example: ETH = $3000, expo = -8
        // ethUsdPrice.price = 3000 * 10^8 = 300000000000
        // USDT price per TICKO = 0.0005 ETH * $3000 = $1.50
        // Result should be 1.5 * 10^6 = 1500000 (USDT has 6 decimals)

        // Validate price is positive (Pyth prices are int64, can be negative)
        require(ethUsdPrice.price > 0, "Invalid ETH price");

        // Safe type conversion from int64 to uint256
        uint256 ethPrice = uint256(int256(ethUsdPrice.price));

        // Get exponent (int32, typically -8 for ETH/USD)
        int32 expo = ethUsdPrice.expo;

        // Calculate: USDT price = (PRICE_PER_TICKO_ETH * ethPrice * 10^expo)
        // Simplified: (0.0005 ETH) * (ETH price in USD) = USD price per TICKO

        uint256 usdPricePerTicko;

        if (expo >= 0) {
            // Positive exponent (unlikely for ETH/USD, but handle it)
            // price = ethPrice * 10^expo
            uint256 multiplier = 10 ** uint256(int256(expo));
            // Multiply before divide for better precision
            usdPricePerTicko = (PRICE_PER_TICKO_ETH * ethPrice * multiplier * 1e6) / 1e18;
        } else {
            // Negative exponent (typical case: expo = -8)
            // price = ethPrice * 10^expo = ethPrice / 10^(-expo)
            uint256 divisor = 10 ** uint256(int256(-expo));

            // Multiply before divide to preserve precision
            // usdPricePerTicko = (PRICE_PER_TICKO_ETH * ethPrice * 1e6) / (1e18 * divisor)
            usdPricePerTicko = (PRICE_PER_TICKO_ETH * ethPrice * 1e6) / (1e18 * divisor);
        }

        // Sanity checks on calculated price
        require(usdPricePerTicko > 0, "Calculated price too small");
        require(usdPricePerTicko < MAX_USDT_PRICE, "Price unreasonably high");

        return usdPricePerTicko;
    }

    // ===========================
    // VIEW FUNCTIONS
    // ===========================

    /// @notice Get remaining TICKO tokens available for purchase
    /// @return remaining Amount of TICKO tokens still available
    function remainingTicko() external view returns (uint256 remaining) {
        return TOTAL_PRESALE_ALLOCATION - totalSold;
    }

    /// @notice Get current USDT price per TICKO (requires recent price update)
    /// @return USDT price per TICKO (6 decimals)
    function getCurrentUsdtPrice() external view returns (uint256) {
        PythStructs.Price memory ethUsdPrice = pyth.getPriceNoOlderThan(
            ethUsdPriceFeedId,
            60 // Price must be no older than 60 seconds
        );
        return _calculateUsdtPrice(ethUsdPrice);
    }

    /// @notice Get presale status
    /// @return _totalSold Total TICKO sold
    /// @return _remaining TICKO remaining
    /// @return _presaleEnded Whether presale has ended
    /// @return _percentSold Percentage sold (in basis points, 10000 = 100%)
    function getPresaleStatus()
        external
        view
        returns (
            uint256 _totalSold,
            uint256 _remaining,
            bool _presaleEnded,
            uint256 _percentSold
        )
    {
        uint256 remaining = TOTAL_PRESALE_ALLOCATION - totalSold;
        uint256 percentSold = (totalSold * 10000) / TOTAL_PRESALE_ALLOCATION;

        return (totalSold, remaining, presaleEnded, percentSold);
    }

    /// @notice Get user purchase information
    /// @param user User address
    /// @return purchased Amount of TICKO purchased
    /// @return claimed Whether user has claimed
    function getUserInfo(address user)
        external
        view
        returns (uint256 purchased, bool claimed)
    {
        return (purchasedAmount[user], hasClaimed[user]);
    }

    // ===========================
    // RECEIVE FUNCTION
    // ===========================

    /// @notice Receive function to accept ETH for Pyth price updates
    receive() external payable {}
}
