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
    uint256 public constant TOTAL_SUPPLY = 25_000_000 * 1e18; // 25 million tokens

    /// @notice Distribution amounts
    uint256 public constant PRESALE_ALLOCATION = 10_000_000 * 1e18; // 10M for Presale (40%)
    uint256 public constant DEX_LIQUIDITY_ALLOCATION = 2_500_000 * 1e18; // 2.5M for DEX Liquidity (10%)
    uint256 public constant ECOSYSTEM_ALLOCATION = 12_500_000 * 1e18; // 12.5M for Ecosystem + Marketing (50%)

    /// @notice Emitted when the token is deployed and initial distribution is complete
    /// @param presaleAddress Address receiving presale allocation
    /// @param dexLiquidityAddress Address receiving DEX liquidity allocation
    /// @param ecosystemAddress Address receiving ecosystem allocation
    event TokenDeployed(
        address indexed presaleAddress,
        address indexed dexLiquidityAddress,
        address indexed ecosystemAddress
    );

    /// @notice Deploys TICKO token with fixed distribution
    /// @param presaleAddress Address to receive 10M tokens for presale
    /// @param dexLiquidityAddress Address to receive 2.5M tokens for DEX liquidity
    /// @param ecosystemAddress Address to receive 12.5M tokens for ecosystem + marketing
    /// @dev Mints entire supply once during deployment, no further minting possible
    constructor(
        address presaleAddress,
        address dexLiquidityAddress,
        address ecosystemAddress
    ) ERC20("Ticko", "TICKO") ERC20Permit("Ticko") {
        require(presaleAddress != address(0), "Invalid presale address");
        require(dexLiquidityAddress != address(0), "Invalid DEX liquidity address");
        require(ecosystemAddress != address(0), "Invalid ecosystem address");

        // Mint entire fixed supply and distribute
        _mint(presaleAddress, PRESALE_ALLOCATION);
        _mint(dexLiquidityAddress, DEX_LIQUIDITY_ALLOCATION);
        _mint(ecosystemAddress, ECOSYSTEM_ALLOCATION);

        emit TokenDeployed(presaleAddress, dexLiquidityAddress, ecosystemAddress);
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
