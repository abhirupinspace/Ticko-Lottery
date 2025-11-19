// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Votes} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {Nonces} from "@openzeppelin/contracts/utils/Nonces.sol";

/// @title TickoToken
/// @notice TICKO is a fixed-supply ERC20 token with voting/snapshot capabilities
/// @dev Uses ERC20Votes for balance snapshots at specific blocks (used for holder rewards)
///      No minting, burning, pausing, or owner privileges - completely immutable
contract TickoToken is ERC20, ERC20Permit, ERC20Votes {
    /// @notice Total fixed supply of TICKO tokens
    uint256 public constant TOTAL_SUPPLY = 2_000_000 * 1e18; // 2 million tokens

    /// @notice Distribution amounts
    uint256 public constant ICO_ALLOCATION = 1_000_000 * 1e18; // 1M for ICO
    uint256 public constant FOUNDER_ALLOCATION = 500_000 * 1e18; // 500k for Founder
    uint256 public constant DAO_ALLOCATION = 500_000 * 1e18; // 500k for DAO Treasury

    /// @notice Emitted when the token is deployed and initial distribution is complete
    /// @param icoAddress Address receiving ICO allocation
    /// @param founderAddress Address receiving founder allocation
    /// @param daoAddress Address receiving DAO allocation
    event TokenDeployed(
        address indexed icoAddress,
        address indexed founderAddress,
        address indexed daoAddress
    );

    /// @notice Deploys TICKO token with fixed distribution
    /// @param icoAddress Address to receive 1M tokens for ICO
    /// @param founderAddress Address to receive 500k tokens for founder
    /// @param daoAddress Address to receive 500k tokens for DAO treasury
    /// @dev Mints entire supply once during deployment, no further minting possible
    constructor(
        address icoAddress,
        address founderAddress,
        address daoAddress
    ) ERC20("Ticko", "TICKO") ERC20Permit("Ticko") {
        require(icoAddress != address(0), "Invalid ICO address");
        require(founderAddress != address(0), "Invalid founder address");
        require(daoAddress != address(0), "Invalid DAO address");

        // Mint entire fixed supply and distribute
        _mint(icoAddress, ICO_ALLOCATION);
        _mint(founderAddress, FOUNDER_ALLOCATION);
        _mint(daoAddress, DAO_ALLOCATION);

        emit TokenDeployed(icoAddress, founderAddress, daoAddress);
    }

    // ===========================
    // OVERRIDE FUNCTIONS
    // ===========================

    /// @dev Required override for ERC20Votes
    function _update(address from, address to, uint256 value)
        internal
        override(ERC20, ERC20Votes)
    {
        super._update(from, to, value);
    }

    /// @dev Required override for ERC20Votes (uses Nonces from ERC20Permit)
    function nonces(address owner)
        public
        view
        override(ERC20Permit, Nonces)
        returns (uint256)
    {
        return super.nonces(owner);
    }
}
