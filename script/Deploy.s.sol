// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {TickoToken} from "../src/TickoToken.sol";
import {TickoLottery} from "../src/TickoLottery.sol";
import {TickoPresale} from "../src/TickoPresale.sol";

/// @title Deploy
/// @notice Deployment script for TICKO lottery system on Sepolia
/// @dev Deploy order: Token → Lottery → Presale, then transfer tokens to Presale
contract Deploy is Script {
    // Sepolia addresses
    address constant USDT_SEPOLIA = 0xaA8E23Fb1079EA71e0a56F48a2aA51851D8433D0; // Sepolia USDT
    address constant GELATO_VRF_OPERATOR_SEPOLIA = 0x2E3e8C1E00BE3C868b2Ad1E14c87B26e3B5a1000; // Update with actual

    // Pyth Network on Sepolia
    address constant PYTH_SEPOLIA = 0xDd24F84d36BF92C65F92307595335bdFab5Bbd21; // Sepolia Pyth
    // ETH/USD price feed ID (same across all chains)
    bytes32 constant ETH_USD_PRICE_FEED_ID = 0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace;

    function run() public {
        // Load deployer private key
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        // Load addresses from env
        address dexLiquidityAddress = vm.envAddress("DEX_LIQUIDITY_ADDRESS");
        address ecosystemAddress = vm.envAddress("ECOSYSTEM_ADDRESS");
        address daoAddress = vm.envAddress("DAO_ADDRESS");

        console.log("========================================");
        console.log("TICKO Lottery Deployment (Updated)");
        console.log("========================================");
        console.log("Deployer:", deployer);
        console.log("DEX Liquidity:", dexLiquidityAddress);
        console.log("Ecosystem:", ecosystemAddress);
        console.log("DAO:", daoAddress);
        console.log("Network: Sepolia");
        console.log("========================================\n");

        vm.startBroadcast(deployerPrivateKey);

        // Step 1: Deploy TICKO Token
        // We deploy with a temporary presale address, then transfer tokens after Presale deployment
        console.log("Step 1: Deploying TickoToken...");
        TickoToken tickoToken = new TickoToken(
            deployer, // Temporary - will transfer to Presale
            dexLiquidityAddress,
            ecosystemAddress
        );
        console.log("TickoToken deployed at:", address(tickoToken));
        console.log("  - Total Supply:", tickoToken.totalSupply() / 1e18, "TICKO");
        console.log("  - Deployer Balance:", tickoToken.balanceOf(deployer) / 1e18, "TICKO");
        console.log("  - DEX Liquidity Balance:", tickoToken.balanceOf(dexLiquidityAddress) / 1e18, "TICKO");
        console.log("  - Ecosystem Balance:", tickoToken.balanceOf(ecosystemAddress) / 1e18, "TICKO\n");

        // Step 2: Deploy Lottery
        console.log("Step 2: Deploying TickoLottery...");
        TickoLottery lottery = new TickoLottery(
            USDT_SEPOLIA,
            address(tickoToken),
            GELATO_VRF_OPERATOR_SEPOLIA,
            daoAddress
        );
        console.log("TickoLottery deployed at:", address(lottery));
        console.log("  - Spins Paused:", lottery.spinsPaused());
        console.log("  - ETH Jackpot Balance:", lottery.ethJackpotBalance());
        console.log("  - USDT Jackpot Balance:", lottery.usdtJackpotBalance(), "USDT\n");

        // Step 3: Deploy Presale
        console.log("Step 3: Deploying TickoPresale...");
        TickoPresale presale = new TickoPresale(
            address(tickoToken),
            USDT_SEPOLIA,
            PYTH_SEPOLIA,
            ETH_USD_PRICE_FEED_ID
        );
        console.log("TickoPresale deployed at:", address(presale));
        console.log("  - Total Allocation:", presale.TOTAL_PRESALE_ALLOCATION() / 1e18, "TICKO");
        console.log("  - Price per TICKO (ETH):", presale.PRICE_PER_TICKO_ETH() / 1e18, "ETH\n");

        // Step 4: Transfer TICKO tokens from deployer to Presale
        console.log("Step 4: Transferring TICKO to Presale...");
        uint256 presaleAllocation = 10_000_000 * 1e18;
        require(tickoToken.transfer(address(presale), presaleAllocation), "Transfer failed");
        console.log("Transferred", presaleAllocation / 1e18, "TICKO to Presale");
        console.log("  - Presale Balance:", tickoToken.balanceOf(address(presale)) / 1e18, "TICKO\n");

        vm.stopBroadcast();

        // Verification
        console.log("========================================");
        console.log("Deployment Summary");
        console.log("========================================");
        console.log("TickoToken:", address(tickoToken));
        console.log("TickoLottery:", address(lottery));
        console.log("TickoPresale:", address(presale));
        console.log("========================================\n");

        console.log("Tokenomics Summary:");
        console.log("  - Total Supply: 25,000,000 TICKO");
        console.log("  - Presale (40%): 10,000,000 TICKO");
        console.log("  - DEX Liquidity (10%): 2,500,000 TICKO");
        console.log("  - Ecosystem (50%): 12,500,000 TICKO");
        console.log("========================================\n");

        console.log("Presale Pricing:");
        console.log("  - ETH: 1 TICKO = 0.0005 ETH (fixed)");
        console.log("  - USDT: Dynamic based on Pyth ETH/USD price feed");
        console.log("========================================\n");

        console.log("Lottery Configuration:");
        console.log("  - ETH Spin Cost: 0.005 ETH");
        console.log("  - USDT Spin Cost: 20 USDT");
        console.log("  - Win Condition: X == Y (strict equality)");
        console.log("  - Dual Jackpot Pools: ETH + USDT");
        console.log("========================================\n");

        console.log("Verification commands:");
        console.log("See script/README.md for detailed verification commands");
        console.log("========================================\n");

        console.log("Next steps:");
        console.log("1. Update .env with Gelato VRF operator address");
        console.log("2. Register contracts with Gelato VRF dashboard");
        console.log("3. Seed lottery jackpots (ETH and/or USDT)");
        console.log("4. Test presale functionality (ETH and USDT purchases)");
        console.log("5. Test lottery spins (ETH and USDT)");
    }
}
