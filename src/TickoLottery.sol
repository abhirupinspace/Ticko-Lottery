// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {GelatoVRFConsumerBase} from "@gelato/vrf-contracts/GelatoVRFConsumerBase.sol";
import {TickoToken} from "./TickoToken.sol";

/// @title TickoLottery
/// @notice Decentralized lottery system with provably fair randomness via Gelato VRF
/// @dev Integrates Gelato VRF for randomness and epoch-based holder rewards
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

    /// @notice Cost per spin in USDT (2 USDT)
    uint256 public constant SPIN_COST = 2 * 1e6; // USDT has 6 decimals

    /// @notice Range for random numbers (1 to 1 billion)
    uint256 public constant RANDOM_RANGE = 1_000_000_000;

    /// @notice Winner payout percentage (80%)
    uint256 public constant WINNER_PERCENTAGE = 80;

    /// @notice Holder reward percentage (20%)
    uint256 public constant HOLDER_PERCENTAGE = 20;

    // ===========================
    // LOTTERY STATE
    // ===========================

    /// @notice Current jackpot balance in USDT
    uint256 public jackpotBalance;

    /// @notice Current jackpot cycle's random number X (set at cycle start)
    uint256 public currentX;

    /// @notice Whether spins are currently paused (during jackpot seeding)
    bool public spinsPaused;

    /// @notice Current epoch number
    uint256 public currentEpoch;

    /// @notice VRF request type enum
    enum RequestType {
        JACKPOT_X, // Request for new jackpot X value
        SPIN_Y // Request for spin Y value
    }

    /// @notice Mapping of VRF request ID to request type
    mapping(uint256 => RequestType) public requestTypes;

    /// @notice Mapping of VRF request ID to player address (for spin requests)
    mapping(uint256 => address) public requestToPlayer;

    // ===========================
    // EPOCH & HOLDER REWARDS
    // ===========================

    /// @notice Information about each reward epoch
    struct Epoch {
        uint256 totalReward; // Total USDT available for this epoch
        uint256 snapshotBlock; // Block number for TICKO holder snapshot
        mapping(address => bool) hasClaimed; // Whether address has claimed
    }

    /// @notice Mapping of epoch ID to epoch data
    mapping(uint256 => Epoch) public epochs;

    // ===========================
    // EVENTS
    // ===========================

    event SpinStarted(address indexed player, uint256 requestId, uint256 amountPaid);
    event SpinResult(address indexed player, uint256 Y, bool isWinner, uint256 jackpotWon);
    event JackpotWon(address indexed winner, uint256 amount, uint256 epoch);
    event NewEpochCreated(uint256 indexed epochId, uint256 reward, uint256 snapshotBlock);
    event HolderRewardClaimed(address indexed holder, uint256 indexed epochId, uint256 amount);
    event JackpotSeeded(address indexed seeder, uint256 amount);
    event NewJackpotCycleStarted(uint256 newX, uint256 jackpotBalance);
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
    /// @param randomness The random number from Gelato VRF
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
        } else if (reqType == RequestType.SPIN_Y) {
            // Processing spin result
            address player = requestToPlayer[requestId];
            // SECURITY FIX: Validate player address
            require(player != address(0), "Invalid player address");
            _handleSpinYFulfillment(randomness, player);
        }

        // Clean up mappings
        delete requestTypes[requestId];
        delete requestToPlayer[requestId];
    }

    // ===========================
    // JACKPOT MANAGEMENT
    // ===========================

    /// @notice Seeds the jackpot with USDT (typically called by ICO or DAO)
    /// @param amount Amount of USDT to add to jackpot
    /// @dev Can be called by anyone, but typically ICO contract or DAO treasury
    function seedPot(uint256 amount) external nonReentrant {
        if (amount == 0) revert InvalidSeedAmount();

        USDT.safeTransferFrom(msg.sender, address(this), amount);
        jackpotBalance += amount;

        emit JackpotSeeded(msg.sender, amount);

        // If spins are paused and we now have a jackpot, start new cycle
        if (spinsPaused && jackpotBalance > 0) {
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
    /// @param randomness The random number from Gelato VRF
    function _handleJackpotXFulfillment(uint256 randomness) internal {
        // Convert randomness to range [1, RANDOM_RANGE]
        currentX = (randomness % RANDOM_RANGE) + 1;

        // Unpause spins - jackpot is ready
        spinsPaused = false;
        emit SpinsPaused(false);
        emit NewJackpotCycleStarted(currentX, jackpotBalance);
    }

    // ===========================
    // SPIN FUNCTIONALITY
    // ===========================

    /// @notice Purchase a lottery spin
    /// @dev Transfers USDT from player, adds to jackpot, requests random Y
    ///      Users pay gas in native ETH for VRF
    function spin() external nonReentrant {
        if (spinsPaused) revert SpinsPausedError();
        if (jackpotBalance == 0) revert NoJackpotToWin();

        address player = msg.sender;

        // Transfer spin cost from player
        USDT.safeTransferFrom(player, address(this), SPIN_COST);

        // Add spin cost to jackpot
        jackpotBalance += SPIN_COST;

        // Request random Y from Gelato VRF
        uint256 requestId = _requestRandomness(
            abi.encode(RequestType.SPIN_Y, player)
        );
        requestTypes[requestId] = RequestType.SPIN_Y;
        requestToPlayer[requestId] = player;

        emit SpinStarted(player, requestId, SPIN_COST);
    }

    /// @notice Handles the fulfillment of spin Y random number
    /// @param randomness The random number from Gelato VRF
    /// @param player The player who initiated the spin
    function _handleSpinYFulfillment(uint256 randomness, address player) internal {
        // Convert randomness to range [1, RANDOM_RANGE]
        uint256 Y = (randomness % RANDOM_RANGE) + 1;

        // Check win condition: X % Y == 0
        bool isWinner = (currentX % Y == 0);

        if (isWinner) {
            _processJackpotWin(player);
            emit SpinResult(player, Y, true, jackpotBalance);
        } else {
            emit SpinResult(player, Y, false, 0);
        }
    }

    /// @notice Processes a jackpot win
    /// @param winner The address of the winner
    function _processJackpotWin(address winner) internal {
        uint256 totalJackpot = jackpotBalance;

        // Calculate payouts
        uint256 winnerPayout = (totalJackpot * WINNER_PERCENTAGE) / 100;
        uint256 holderReward = totalJackpot - winnerPayout; // Remaining 20%

        // Reset jackpot
        jackpotBalance = 0;

        // Pay winner immediately
        USDT.safeTransfer(winner, winnerPayout);

        // Create new epoch for holder rewards
        uint256 epochId = currentEpoch++;
        Epoch storage newEpoch = epochs[epochId];
        newEpoch.totalReward = holderReward;
        // SECURITY FIX: Use previous block to prevent frontrunning
        newEpoch.snapshotBlock = block.number - 1;

        emit JackpotWon(winner, winnerPayout, epochId);
        emit NewEpochCreated(epochId, holderReward, block.number);

        // Pause spins until jackpot is seeded again
        spinsPaused = true;
        emit SpinsPaused(true);
    }

    // ===========================
    // HOLDER REWARDS
    // ===========================

    /// @notice Claim holder rewards for a specific epoch
    /// @param epochId The epoch ID to claim from
    /// @param withdrawAmount Amount to withdraw (0 = withdraw all)
    /// @param seedAmount Amount to seed back to jackpot (0 = seed none)
    /// @dev Supports three modes: withdraw all, seed all, or split between both
    function claimHolderReward(
        uint256 epochId,
        uint256 withdrawAmount,
        uint256 seedAmount
    ) external nonReentrant {
        if (epochId >= currentEpoch) revert EpochDoesNotExist();

        Epoch storage epoch = epochs[epochId];

        if (epoch.hasClaimed[msg.sender]) revert AlreadyClaimed();

        // Calculate user's share based on TICKO balance at snapshot block
        uint256 userBalance = TICKO_TOKEN.getPastVotes(msg.sender, epoch.snapshotBlock);
        uint256 totalSupply = TICKO_TOKEN.getPastTotalSupply(epoch.snapshotBlock);

        if (userBalance == 0) revert NoRewardToClaim();

        uint256 userReward = (epoch.totalReward * userBalance) / totalSupply;

        // Mark as claimed
        epoch.hasClaimed[msg.sender] = true;

        // Handle distribution based on user preference
        if (withdrawAmount == 0 && seedAmount == 0) {
            // Default: withdraw all
            USDT.safeTransfer(msg.sender, userReward);
        } else {
            require(withdrawAmount + seedAmount == userReward, "Invalid split");

            if (withdrawAmount > 0) {
                USDT.safeTransfer(msg.sender, withdrawAmount);
            }

            if (seedAmount > 0) {
                jackpotBalance += seedAmount;
                emit JackpotSeeded(msg.sender, seedAmount);

                // If spins are paused and we now have a jackpot, start new cycle
                if (spinsPaused && jackpotBalance > 0) {
                    _startNewJackpotCycle();
                }
            }
        }

        emit HolderRewardClaimed(msg.sender, epochId, userReward);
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
    /// @return totalReward Total reward for the epoch
    /// @return snapshotBlock Block number of the snapshot
    function getEpochInfo(uint256 epochId)
        external
        view
        returns (uint256 totalReward, uint256 snapshotBlock)
    {
        Epoch storage epoch = epochs[epochId];
        return (epoch.totalReward, epoch.snapshotBlock);
    }

    /// @notice Calculate pending reward for a holder in an epoch
    /// @param epochId The epoch ID
    /// @param holder The holder address
    /// @return reward The pending reward amount (0 if already claimed)
    function calculatePendingReward(uint256 epochId, address holder)
        external
        view
        returns (uint256 reward)
    {
        if (epochId >= currentEpoch) return 0;

        Epoch storage epoch = epochs[epochId];

        if (epoch.hasClaimed[holder]) return 0;

        uint256 userBalance = TICKO_TOKEN.getPastVotes(holder, epoch.snapshotBlock);
        if (userBalance == 0) return 0;

        uint256 totalSupply = TICKO_TOKEN.getPastTotalSupply(epoch.snapshotBlock);
        return (epoch.totalReward * userBalance) / totalSupply;
    }

    /// @notice Get current lottery state
    /// @return _jackpotBalance Current jackpot balance
    /// @return _currentX Current X value
    /// @return _spinsPaused Whether spins are paused
    /// @return _currentEpoch Current epoch number
    function getLotteryState()
        external
        view
        returns (
            uint256 _jackpotBalance,
            uint256 _currentX,
            bool _spinsPaused,
            uint256 _currentEpoch
        )
    {
        return (jackpotBalance, currentX, spinsPaused, currentEpoch);
    }
}
