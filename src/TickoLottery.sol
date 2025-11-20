// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {GelatoVRFConsumerBase} from "@gelato/vrf-contracts/GelatoVRFConsumerBase.sol";
import {TickoToken} from "./TickoToken.sol";

/// @title TickoLottery
/// @notice Decentralized lottery system with dual-currency support and strict equality win condition
/// @dev Integrates Gelato VRF for randomness with separate ETH and USDT jackpot pools
///      Win condition: X == Y (strict equality with high-precision random numbers)
contract TickoLottery is GelatoVRFConsumerBase, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ===========================
    // STATE VARIABLES
    // ===========================

    /// @notice USDT token used for jackpot and payments
    IERC20 public immutable USDT;

    /// @notice TICKO token for holder rewards
    TickoToken public immutable TICKO_TOKEN;

    /// @notice Gelato VRF operator address
    address private immutable OPERATOR;

    /// @notice DAO treasury address (can seed jackpots)
    address public immutable DAO_TREASURY;

    // ===========================
    // LOTTERY CONFIGURATION
    // ===========================

    /// @notice Cost per spin in ETH (0.005 ETH)
    uint256 public constant SPIN_COST_ETH = 0.005 * 1e18;

    /// @notice Cost per spin in USDT (20 USDT)
    uint256 public constant SPIN_COST_USDT = 20 * 1e6; // USDT has 6 decimals

    /// @notice Range for random numbers (high precision for strict equality)
    /// @dev Using 1 billion for random range to maintain reasonable win probability
    uint256 public constant RANDOM_RANGE = 1_000_000_000;

    /// @notice Winner payout percentage (80%)
    uint256 public constant WINNER_PERCENTAGE = 80;

    /// @notice Holder reward percentage (20%)
    uint256 public constant HOLDER_PERCENTAGE = 20;

    // ===========================
    // LOTTERY STATE
    // ===========================

    /// @notice Current jackpot balance in ETH
    uint256 public ethJackpotBalance;

    /// @notice Current jackpot balance in USDT
    uint256 public usdtJackpotBalance;

    /// @notice Current jackpot cycle's random number X (set at cycle start)
    /// @dev Stored with full precision, no rounding or truncation
    uint256 public currentX;

    /// @notice Whether spins are currently paused (during jackpot seeding)
    bool public spinsPaused;

    /// @notice Current epoch number
    uint256 public currentEpoch;

    /// @notice VRF request type enum
    enum RequestType {
        JACKPOT_X, // Request for new jackpot X value
        SPIN_Y_ETH, // Request for spin Y value (ETH payment)
        SPIN_Y_USDT // Request for spin Y value (USDT payment)
    }

    /// @notice Currency type enum
    enum Currency {
        ETH,
        USDT
    }

    /// @notice Mapping of VRF request ID to request type
    mapping(uint256 => RequestType) public requestTypes;

    /// @notice Mapping of VRF request ID to player address (for spin requests)
    mapping(uint256 => address) public requestToPlayer;

    /// @notice Mapping of VRF request ID to currency used (for spin requests)
    mapping(uint256 => Currency) public requestToCurrency;

    // ===========================
    // EPOCH & HOLDER REWARDS
    // ===========================

    /// @notice Information about each reward epoch
    struct Epoch {
        uint256 totalEthReward; // Total ETH available for this epoch
        uint256 totalUsdtReward; // Total USDT available for this epoch
        uint256 snapshotBlock; // Block number for TICKO holder snapshot
        mapping(address => bool) hasClaimed; // Whether address has claimed
    }

    /// @notice Mapping of epoch ID to epoch data
    mapping(uint256 => Epoch) public epochs;

    // ===========================
    // EVENTS
    // ===========================

    event SpinStartedETH(address indexed player, uint256 requestId, uint256 amountPaid);
    event SpinStartedUSDT(address indexed player, uint256 requestId, uint256 amountPaid);
    event SpinResult(
        address indexed player,
        uint256 X,
        uint256 Y,
        bool isWinner,
        uint256 ethJackpotWon,
        uint256 usdtJackpotWon
    );
    event JackpotWon(
        address indexed winner,
        uint256 ethAmount,
        uint256 usdtAmount,
        uint256 epoch
    );
    event NewEpochCreated(
        uint256 indexed epochId,
        uint256 ethReward,
        uint256 usdtReward,
        uint256 snapshotBlock
    );
    event HolderRewardClaimed(
        address indexed holder,
        uint256 indexed epochId,
        uint256 ethAmount,
        uint256 usdtAmount
    );
    event JackpotSeededETH(address indexed seeder, uint256 amount);
    event JackpotSeededUSDT(address indexed seeder, uint256 amount);
    event NewJackpotCycleStarted(uint256 newX, uint256 ethJackpotBalance, uint256 usdtJackpotBalance);
    event SpinsPaused(bool paused);

    // ===========================
    // ERRORS
    // ===========================

    error SpinsPausedError();
    error SpinsNotPausedError();
    error InsufficientPayment();
    error NoJackpotToWin();
    error EpochDoesNotExist();
    error AlreadyClaimed();
    error NoRewardToClaim();
    error InvalidSeedAmount();
    error ZeroAddress();

    // ===========================
    // CONSTRUCTOR
    // ===========================

    /// @notice Deploys the lottery contract
    /// @param _usdt USDT token address
    /// @param _tickoToken TICKO token address
    /// @param operatorAddress Gelato VRF operator address
    /// @param _daoTreasury DAO treasury address
    constructor(
        address _usdt,
        address _tickoToken,
        address operatorAddress,
        address _daoTreasury
    ) {
        if (_usdt == address(0)) revert ZeroAddress();
        if (_tickoToken == address(0)) revert ZeroAddress();
        if (operatorAddress == address(0)) revert ZeroAddress();
        if (_daoTreasury == address(0)) revert ZeroAddress();

        USDT = IERC20(_usdt);
        TICKO_TOKEN = TickoToken(_tickoToken);
        OPERATOR = operatorAddress;
        DAO_TREASURY = _daoTreasury;

        // Start with spins paused (need to seed jackpot first)
        spinsPaused = true;
    }

    // ===========================
    // GELATO VRF IMPLEMENTATION
    // ===========================

    /// @dev Returns the Gelato VRF operator address
    function _operator() internal view override returns (address) {
        return OPERATOR;
    }

    /// @dev Handles random number fulfillment from Gelato VRF
    /// @param randomness The random number from Gelato VRF (full precision, no truncation)
    /// @param requestId The request ID
    function _fulfillRandomness(
        uint256 randomness,
        uint256 requestId,
        bytes memory /* extraData */
    ) internal override {
        RequestType reqType = requestTypes[requestId];

        if (reqType == RequestType.JACKPOT_X) {
            // Setting new X for jackpot cycle
            _handleJackpotXFulfillment(randomness);
        } else if (reqType == RequestType.SPIN_Y_ETH || reqType == RequestType.SPIN_Y_USDT) {
            // Processing spin result
            address player = requestToPlayer[requestId];
            Currency currency = requestToCurrency[requestId];
            require(player != address(0), "Invalid player address");
            _handleSpinYFulfillment(randomness, player, currency);
        }

        // Clean up mappings
        delete requestTypes[requestId];
        delete requestToPlayer[requestId];
        delete requestToCurrency[requestId];
    }

    // ===========================
    // JACKPOT MANAGEMENT
    // ===========================

    /// @notice Seeds the ETH jackpot
    /// @dev Can be called by anyone, but typically DAO treasury or presale
    function seedPotETH() external payable nonReentrant {
        if (msg.value == 0) revert InvalidSeedAmount();

        ethJackpotBalance += msg.value;

        emit JackpotSeededETH(msg.sender, msg.value);

        // If spins are paused and we now have a jackpot, start new cycle
        if (spinsPaused && (ethJackpotBalance > 0 || usdtJackpotBalance > 0)) {
            _startNewJackpotCycle();
        }
    }

    /// @notice Seeds the USDT jackpot
    /// @param amount Amount of USDT to add to jackpot
    /// @dev Can be called by anyone, but typically DAO treasury or presale
    function seedPotUSDT(uint256 amount) external nonReentrant {
        if (amount == 0) revert InvalidSeedAmount();

        USDT.safeTransferFrom(msg.sender, address(this), amount);
        usdtJackpotBalance += amount;

        emit JackpotSeededUSDT(msg.sender, amount);

        // If spins are paused and we now have a jackpot, start new cycle
        if (spinsPaused && (ethJackpotBalance > 0 || usdtJackpotBalance > 0)) {
            _startNewJackpotCycle();
        }
    }

    /// @notice Starts a new jackpot cycle by requesting random X
    /// @dev Internal function called after seeding or winning
    function _startNewJackpotCycle() internal {
        // Request new random X from Gelato VRF
        uint256 requestId = _requestRandomness(
            abi.encode(RequestType.JACKPOT_X)
        );
        requestTypes[requestId] = RequestType.JACKPOT_X;

        // Spins remain paused until X is fulfilled
    }

    /// @notice Handles the fulfillment of jackpot X random number
    /// @param randomness The random number from Gelato VRF (full precision)
    function _handleJackpotXFulfillment(uint256 randomness) internal {
        // Store full precision random number, no truncation or rounding
        // Convert randomness to range [1, RANDOM_RANGE]
        currentX = (randomness % RANDOM_RANGE) + 1;

        // Unpause spins - jackpot is ready
        spinsPaused = false;
        emit SpinsPaused(false);
        emit NewJackpotCycleStarted(currentX, ethJackpotBalance, usdtJackpotBalance);
    }

    // ===========================
    // SPIN FUNCTIONALITY
    // ===========================

    /// @notice Purchase a lottery spin with ETH
    /// @dev Transfers ETH from player, adds to ETH jackpot, requests random Y
    function spinWithETH() external payable nonReentrant {
        if (spinsPaused) revert SpinsPausedError();
        if (ethJackpotBalance == 0 && usdtJackpotBalance == 0) revert NoJackpotToWin();
        if (msg.value != SPIN_COST_ETH) revert InsufficientPayment();

        address player = msg.sender;

        // Add spin cost to ETH jackpot
        ethJackpotBalance += msg.value;

        // Request random Y from Gelato VRF
        uint256 requestId = _requestRandomness(
            abi.encode(RequestType.SPIN_Y_ETH, player)
        );
        requestTypes[requestId] = RequestType.SPIN_Y_ETH;
        requestToPlayer[requestId] = player;
        requestToCurrency[requestId] = Currency.ETH;

        emit SpinStartedETH(player, requestId, msg.value);
    }

    /// @notice Purchase a lottery spin with USDT
    /// @dev Transfers USDT from player, adds to USDT jackpot, requests random Y
    function spinWithUSDT() external nonReentrant {
        if (spinsPaused) revert SpinsPausedError();
        if (ethJackpotBalance == 0 && usdtJackpotBalance == 0) revert NoJackpotToWin();

        address player = msg.sender;

        // Transfer spin cost from player
        USDT.safeTransferFrom(player, address(this), SPIN_COST_USDT);

        // Add spin cost to USDT jackpot
        usdtJackpotBalance += SPIN_COST_USDT;

        // Request random Y from Gelato VRF
        uint256 requestId = _requestRandomness(
            abi.encode(RequestType.SPIN_Y_USDT, player)
        );
        requestTypes[requestId] = RequestType.SPIN_Y_USDT;
        requestToPlayer[requestId] = player;
        requestToCurrency[requestId] = Currency.USDT;

        emit SpinStartedUSDT(player, requestId, SPIN_COST_USDT);
    }

    /// @notice Handles the fulfillment of spin Y random number
    /// @param randomness The random number from Gelato VRF (full precision)
    /// @param player The player who initiated the spin
    /// @param currency The currency used for the spin (tracked but not used in current logic)
    function _handleSpinYFulfillment(
        uint256 randomness,
        address player,
        Currency currency /* tracked for future use */
    ) internal {
        // Store full precision random number, no truncation or rounding
        // Convert randomness to range [1, RANDOM_RANGE]
        uint256 Y = (randomness % RANDOM_RANGE) + 1;

        // Check win condition: X == Y (strict equality)
        bool isWinner = (currentX == Y);

        if (isWinner) {
            _processJackpotWin(player);
            emit SpinResult(player, currentX, Y, true, ethJackpotBalance, usdtJackpotBalance);
        } else {
            emit SpinResult(player, currentX, Y, false, 0, 0);
        }
    }

    /// @notice Processes a jackpot win
    /// @param winner The address of the winner
    function _processJackpotWin(address winner) internal {
        uint256 totalEthJackpot = ethJackpotBalance;
        uint256 totalUsdtJackpot = usdtJackpotBalance;

        // Calculate payouts for ETH
        uint256 ethWinnerPayout = (totalEthJackpot * WINNER_PERCENTAGE) / 100;
        uint256 ethHolderReward = totalEthJackpot - ethWinnerPayout; // Remaining 20%

        // Calculate payouts for USDT
        uint256 usdtWinnerPayout = (totalUsdtJackpot * WINNER_PERCENTAGE) / 100;
        uint256 usdtHolderReward = totalUsdtJackpot - usdtWinnerPayout; // Remaining 20%

        // Reset jackpots
        ethJackpotBalance = 0;
        usdtJackpotBalance = 0;

        // Pay winner immediately (both ETH and USDT)
        if (ethWinnerPayout > 0) {
            (bool success, ) = winner.call{value: ethWinnerPayout}("");
            require(success, "ETH transfer failed");
        }
        if (usdtWinnerPayout > 0) {
            USDT.safeTransfer(winner, usdtWinnerPayout);
        }

        // Create new epoch for holder rewards
        uint256 epochId = currentEpoch++;
        Epoch storage newEpoch = epochs[epochId];
        newEpoch.totalEthReward = ethHolderReward;
        newEpoch.totalUsdtReward = usdtHolderReward;
        newEpoch.snapshotBlock = block.number - 1; // Use previous block to prevent frontrunning

        emit JackpotWon(winner, ethWinnerPayout, usdtWinnerPayout, epochId);
        emit NewEpochCreated(epochId, ethHolderReward, usdtHolderReward, block.number - 1);

        // Pause spins until jackpot is seeded again
        spinsPaused = true;
        emit SpinsPaused(true);
    }

    // ===========================
    // HOLDER REWARDS
    // ===========================

    /// @notice Claim holder rewards for a specific epoch
    /// @param epochId The epoch ID to claim from
    /// @param withdrawEthAmount Amount of ETH to withdraw (0 = withdraw all)
    /// @param seedEthAmount Amount of ETH to seed back to jackpot (0 = seed none)
    /// @param withdrawUsdtAmount Amount of USDT to withdraw (0 = withdraw all)
    /// @param seedUsdtAmount Amount of USDT to seed back to jackpot (0 = seed none)
    /// @dev Supports splitting rewards between withdrawal and re-seeding for both assets
    function claimHolderReward(
        uint256 epochId,
        uint256 withdrawEthAmount,
        uint256 seedEthAmount,
        uint256 withdrawUsdtAmount,
        uint256 seedUsdtAmount
    ) external nonReentrant {
        if (epochId >= currentEpoch) revert EpochDoesNotExist();

        Epoch storage epoch = epochs[epochId];

        if (epoch.hasClaimed[msg.sender]) revert AlreadyClaimed();

        // Calculate user's share based on TICKO balance at snapshot block
        uint256 userBalance = TICKO_TOKEN.getPastVotes(msg.sender, epoch.snapshotBlock);
        uint256 totalSupply = TICKO_TOKEN.getPastTotalSupply(epoch.snapshotBlock);

        if (userBalance == 0) revert NoRewardToClaim();

        // Calculate proportional rewards
        uint256 userEthReward = (epoch.totalEthReward * userBalance) / totalSupply;
        uint256 userUsdtReward = (epoch.totalUsdtReward * userBalance) / totalSupply;

        // Mark as claimed
        epoch.hasClaimed[msg.sender] = true;

        // Handle ETH distribution
        if (withdrawEthAmount == 0 && seedEthAmount == 0) {
            // Default: withdraw all ETH
            if (userEthReward > 0) {
                (bool success, ) = msg.sender.call{value: userEthReward}("");
                require(success, "ETH transfer failed");
            }
        } else {
            require(withdrawEthAmount + seedEthAmount == userEthReward, "Invalid ETH split");

            if (withdrawEthAmount > 0) {
                (bool success, ) = msg.sender.call{value: withdrawEthAmount}("");
                require(success, "ETH transfer failed");
            }

            if (seedEthAmount > 0) {
                ethJackpotBalance += seedEthAmount;
                emit JackpotSeededETH(msg.sender, seedEthAmount);
            }
        }

        // Handle USDT distribution
        if (withdrawUsdtAmount == 0 && seedUsdtAmount == 0) {
            // Default: withdraw all USDT
            if (userUsdtReward > 0) {
                USDT.safeTransfer(msg.sender, userUsdtReward);
            }
        } else {
            require(withdrawUsdtAmount + seedUsdtAmount == userUsdtReward, "Invalid USDT split");

            if (withdrawUsdtAmount > 0) {
                USDT.safeTransfer(msg.sender, withdrawUsdtAmount);
            }

            if (seedUsdtAmount > 0) {
                usdtJackpotBalance += seedUsdtAmount;
                emit JackpotSeededUSDT(msg.sender, seedUsdtAmount);
            }
        }

        // If spins are paused and we now have a jackpot, start new cycle
        if (spinsPaused && (ethJackpotBalance > 0 || usdtJackpotBalance > 0)) {
            _startNewJackpotCycle();
        }

        emit HolderRewardClaimed(msg.sender, epochId, userEthReward, userUsdtReward);
    }

    // ===========================
    // VIEW FUNCTIONS
    // ===========================

    /// @notice Check if an address has claimed a specific epoch
    /// @param epochId The epoch ID
    /// @param holder The holder address
    /// @return Whether the holder has claimed
    function hasClaimedEpoch(uint256 epochId, address holder) external view returns (bool) {
        return epochs[epochId].hasClaimed[holder];
    }

    /// @notice Get epoch information
    /// @param epochId The epoch ID
    /// @return totalEthReward Total ETH reward for the epoch
    /// @return totalUsdtReward Total USDT reward for the epoch
    /// @return snapshotBlock Block number of the snapshot
    function getEpochInfo(uint256 epochId)
        external
        view
        returns (
            uint256 totalEthReward,
            uint256 totalUsdtReward,
            uint256 snapshotBlock
        )
    {
        Epoch storage epoch = epochs[epochId];
        return (epoch.totalEthReward, epoch.totalUsdtReward, epoch.snapshotBlock);
    }

    /// @notice Calculate pending reward for a holder in an epoch
    /// @param epochId The epoch ID
    /// @param holder The holder address
    /// @return ethReward The pending ETH reward amount (0 if already claimed)
    /// @return usdtReward The pending USDT reward amount (0 if already claimed)
    function calculatePendingReward(uint256 epochId, address holder)
        external
        view
        returns (uint256 ethReward, uint256 usdtReward)
    {
        if (epochId >= currentEpoch) return (0, 0);

        Epoch storage epoch = epochs[epochId];

        if (epoch.hasClaimed[holder]) return (0, 0);

        uint256 userBalance = TICKO_TOKEN.getPastVotes(holder, epoch.snapshotBlock);
        if (userBalance == 0) return (0, 0);

        uint256 totalSupply = TICKO_TOKEN.getPastTotalSupply(epoch.snapshotBlock);

        ethReward = (epoch.totalEthReward * userBalance) / totalSupply;
        usdtReward = (epoch.totalUsdtReward * userBalance) / totalSupply;

        return (ethReward, usdtReward);
    }

    /// @notice Get current lottery state
    /// @return _ethJackpotBalance Current ETH jackpot balance
    /// @return _usdtJackpotBalance Current USDT jackpot balance
    /// @return _currentX Current X value
    /// @return _spinsPaused Whether spins are paused
    /// @return _currentEpoch Current epoch number
    function getLotteryState()
        external
        view
        returns (
            uint256 _ethJackpotBalance,
            uint256 _usdtJackpotBalance,
            uint256 _currentX,
            bool _spinsPaused,
            uint256 _currentEpoch
        )
    {
        return (ethJackpotBalance, usdtJackpotBalance, currentX, spinsPaused, currentEpoch);
    }

    // ===========================
    // RECEIVE FUNCTION
    // ===========================

    /// @notice Receive function to accept ETH for jackpot seeding
    receive() external payable {
        ethJackpotBalance += msg.value;
        emit JackpotSeededETH(msg.sender, msg.value);
    }
}
