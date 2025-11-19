// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @title GelatoRelayContext
/// @notice Helper contract for Gelato Relay integration (gasless transactions)
/// @dev When users interact via Gelato Relay, their address is appended to calldata
///      This contract provides utilities to extract the actual user address
abstract contract GelatoRelayContext {
    /// @notice Gelato Relay contract address (set per chain)
    address private immutable GELATO_RELAY;

    /// @notice Constructor to set Gelato Relay address
    /// @param _gelatoRelay Gelato Relay contract address for this chain
    constructor(address _gelatoRelay) {
        GELATO_RELAY = _gelatoRelay;
    }

    /// @notice Extract the actual user address from call context
    /// @dev If called via Gelato Relay, extracts user from calldata
    ///      Otherwise returns msg.sender
    /// @return user The actual user address
    function _getMsgSender() internal view returns (address user) {
        if (msg.sender == GELATO_RELAY && msg.data.length >= 20) {
            // Extract user address from last 20 bytes of calldata
            assembly {
                user := shr(96, calldataload(sub(calldatasize(), 20)))
            }
        } else {
            user = msg.sender;
        }
    }

    /// @notice Get the Gelato Relay address for this chain
    /// @return relay Gelato Relay contract address
    function getGelatoRelay() external view returns (address relay) {
        return GELATO_RELAY;
    }
}
