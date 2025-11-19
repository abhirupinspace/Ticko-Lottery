// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {IGelatoVRFConsumer} from "@gelato/vrf-contracts/IGelatoVRFConsumer.sol";

/// @title MockVRFOperator
/// @notice Mock Gelato VRF operator for testing
/// @dev Simulates Gelato VRF by immediately fulfilling randomness requests
contract MockVRFOperator {
    /// @notice Fulfill a randomness request with a provided random number
    /// @param consumer The VRF consumer contract
    /// @param randomness The random number to provide
    /// @param dataWithRound The encoded data from the request
    function fulfillRandomness(
        address consumer,
        uint256 randomness,
        bytes calldata dataWithRound
    ) external {
        IGelatoVRFConsumer(consumer).fulfillRandomness(randomness, dataWithRound);
    }

    /// @notice Helper function to fulfill with a specific round and data
    /// @param consumer The VRF consumer contract
    /// @param randomness The random number
    /// @param round The drand round
    /// @param data The request data (requestId, extraData)
    function fulfillRandomnessWithData(
        address consumer,
        uint256 randomness,
        uint256 round,
        bytes memory data
    ) external {
        bytes memory dataWithRound = abi.encode(round, data);
        IGelatoVRFConsumer(consumer).fulfillRandomness(randomness, dataWithRound);
    }
}
