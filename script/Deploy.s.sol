// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {TickoToken} from "../src/TickoToken.sol";
import {TickoLottery} from "../src/TickoLottery.sol";
import {TickoICO} from "../src/TickoICO.sol";

/// @title Deploy
/// @notice Deployment script for TICKO lottery system on Sepolia
/// @dev Deploy order: Token → Lottery → ICO, then transfer tokens to ICO
contract Deploy is Script {
    // Sepolia addresses
    address constant USDT_SEPOLIA = 0xaA8E23Fb1079EA71e0a56F48a2aA51851D8433D0; // Sepolia USDT
    address constant GELATO_VRF_OPERATOR_SEPOLIA = 0x2E3e8C1E00BE3C868b2Ad1E14c87B26e3B5a1000; // Update with actual

    function run() public {
        // Load deployer private key
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        // Load addresses from env
        address founderAddress = vm.envAddress("FOUNDER_ADDRESS");
        address daoAddress = vm.envAddress("DAO_ADDRESS");

        console.log("========================================");
        console.log("TICKO Lottery Deployment");
        console.log("========================================");
        console.log("Deployer:", deployer);
        console.log("Founder:", founderAddress);
        console.log("DAO:", daoAddress);
        console.log("Network: Sepolia");
        console.log("========================================\n");

        vm.startBroadcast(deployerPrivateKey);

        // Step 1: Deploy TICKO Token
        // We deploy with a temporary ICO address, then transfer tokens after ICO deployment
        console.log("Step 1: Deploying TickoToken...");
        TickoToken tickoToken = new TickoToken(
            deployer, // Temporary - will transfer to ICO
            founderAddress,
            daoAddress
        );
        console.log("TickoToken deployed at:", address(tickoToken));
        console.log("  - Total Supply:", tickoToken.totalSupply() / 1e18, "TICKO");
        console.log("  - Deployer Balance:", tickoToken.balanceOf(deployer) / 1e18, "TICKO");
        console.log("  - Founder Balance:", tickoToken.balanceOf(founderAddress) / 1e18, "TICKO");
        console.log("  - DAO Balance:", tickoToken.balanceOf(daoAddress) / 1e18, "TICKO\n");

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
        console.log("  - Jackpot Balance:", lottery.jackpotBalance(), "USDT\n");

        // Step 3: Deploy ICO
        console.log("Step 3: Deploying TickoICO...");
        TickoICO ico = new TickoICO(
            address(tickoToken),
            USDT_SEPOLIA,
            address(lottery)
        );
        console.log("TickoICO deployed at:", address(ico));
        console.log("  - Total Allocation:", ico.TOTAL_ICO_ALLOCATION() / 1e18, "TICKO");
        console.log("  - Price per TICKO:", ico.PRICE_PER_TICKO() / 1e6, "USDT\n");

        // Step 4: Transfer TICKO tokens from deployer to ICO
        console.log("Step 4: Transferring TICKO to ICO...");
        uint256 icoAllocation = 1_000_000 * 1e18;
        require(tickoToken.transfer(address(ico), icoAllocation), "Transfer failed");
        console.log("Transferred", icoAllocation / 1e18, "TICKO to ICO");
        console.log("  - ICO Balance:", tickoToken.balanceOf(address(ico)) / 1e18, "TICKO\n");

        vm.stopBroadcast();

        // Verification
        console.log("========================================");
        console.log("Deployment Summary");
        console.log("========================================");
        console.log("TickoToken:", address(tickoToken));
        console.log("TickoLottery:", address(lottery));
        console.log("TickoICO:", address(ico));
        console.log("========================================\n");

        console.log("Verification commands:");
        console.log("See script/README.md for detailed verification commands");
        console.log("========================================\n");

        console.log("Next steps:");
        console.log("1. Update .env with Gelato VRF operator address");
        console.log("2. Register contracts with Gelato VRF dashboard");
        console.log("3. Seed lottery jackpot via ICO or DAO");
        console.log("4. Test spin functionality");
    }
}
