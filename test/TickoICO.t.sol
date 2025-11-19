// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {TickoToken} from "../src/TickoToken.sol";
import {TickoICO} from "../src/TickoICO.sol";
import {TickoLottery} from "../src/TickoLottery.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {MockVRFOperator} from "./mocks/MockVRFOperator.sol";

contract TickoICOTest is Test {
    TickoToken public tickoToken;
    MockERC20 public usdt;
    TickoICO public ico;
    TickoLottery public lottery;
    MockVRFOperator public vrfOperator;

    address public founder = makeAddr("founder");
    address public dao = makeAddr("dao");
    address public buyer1 = makeAddr("buyer1");
    address public buyer2 = makeAddr("buyer2");

    function setUp() public {
        // Set timestamp to after Gelato VRF genesis (Aug 2023)
        vm.warp(1692803367 + 1 days);

        // Deploy tokens
        usdt = new MockERC20("USDT", "USDT", 6);
        vrfOperator = new MockVRFOperator();

        // Deploy TICKO token with temporary addresses, we'll give ICO the tokens after
        address tempIco = makeAddr("tempICO");
        tickoToken = new TickoToken(tempIco, founder, dao);

        // Deploy lottery
        lottery = new TickoLottery(
            address(usdt),
            address(tickoToken),
            address(vrfOperator),
            dao
        );

        // Deploy ICO
        ico = new TickoICO(address(tickoToken), address(usdt), address(lottery));

        // Transfer TICKO from tempICO to actual ICO contract
        vm.prank(tempIco);
        require(tickoToken.transfer(address(ico), 1_000_000 * 1e18), "Transfer failed");

        // Fund buyers with USDT
        usdt.mint(buyer1, 3_000_000 * 1e6); // 3M USDT
        usdt.mint(buyer2, 3_000_000 * 1e6); // 3M USDT

        // Approve ICO to spend USDT
        vm.prank(buyer1);
        usdt.approve(address(ico), type(uint256).max);

        vm.prank(buyer2);
        usdt.approve(address(ico), type(uint256).max);
    }

    // ===========================
    // DEPLOYMENT TESTS
    // ===========================

    function test_Deployment() public view {
        assertEq(address(ico.TICKO_TOKEN()), address(tickoToken));
        assertEq(address(ico.USDT()), address(usdt));
        assertEq(address(ico.LOTTERY()), address(lottery));
        assertEq(ico.totalSold(), 0);
        assertEq(ico.finalized(), false);
    }

    function test_Constants() public view {
        assertEq(ico.TOTAL_ICO_ALLOCATION(), 1_000_000 * 1e18);
        assertEq(ico.PRICE_PER_TICKO(), 2 * 1e6); // 2 USDT
    }

    // ===========================
    // PURCHASE TESTS
    // ===========================

    function test_BuyTicko() public {
        uint256 usdtAmount = 1000 * 1e6; // 1000 USDT
        uint256 expectedTicko = 500 * 1e18; // 500 TICKO

        vm.prank(buyer1);
        ico.buyTicko(usdtAmount);

        assertEq(ico.totalSold(), expectedTicko, "Should record correct amount sold");
        assertEq(tickoToken.balanceOf(buyer1), expectedTicko, "Buyer should receive TICKO");
        assertEq(usdt.balanceOf(address(ico)), usdtAmount, "ICO should hold USDT");
    }

    function test_DelegateTokens() public {
        // Buy tokens first
        vm.prank(buyer1);
        ico.buyTicko(1000 * 1e6);

        // Before delegation - no voting power
        assertEq(tickoToken.getVotes(buyer1), 0, "Should have no votes before delegation");

        // Buyer must delegate directly on the token contract
        vm.prank(buyer1);
        tickoToken.delegate(buyer1);

        // After delegation - has voting power
        assertEq(tickoToken.delegates(buyer1), buyer1, "Should be delegated to self");
        assertEq(tickoToken.getVotes(buyer1), 500 * 1e18, "Should have voting power after delegation");
    }

    function test_MultiplePurchases() public {
        vm.prank(buyer1);
        ico.buyTicko(1000 * 1e6); // 500 TICKO

        vm.prank(buyer2);
        ico.buyTicko(2000 * 1e6); // 1000 TICKO

        assertEq(ico.totalSold(), 1500 * 1e18, "Total sold should be 1500 TICKO");
        assertEq(tickoToken.balanceOf(buyer1), 500 * 1e18);
        assertEq(tickoToken.balanceOf(buyer2), 1000 * 1e18);
    }

    function testFuzz_BuyTicko(uint96 usdtAmount) public {
        usdtAmount = uint96(bound(usdtAmount, 2 * 1e6, 500_000 * 1e6)); // 2 to 500k USDT

        uint256 expectedTicko = (uint256(usdtAmount) * 1e18) / (2 * 1e6);

        vm.prank(buyer1);
        ico.buyTicko(usdtAmount);

        assertEq(tickoToken.balanceOf(buyer1), expectedTicko);
    }

    function test_RevertWhen_BuyAfterFinalized() public {
        // Buy all tokens
        vm.prank(buyer1);
        ico.buyTicko(2_000_000 * 1e6); // Buy entire allocation

        // Try to buy more
        vm.expectRevert(TickoICO.ICOAlreadyFinalized.selector);
        vm.prank(buyer2);
        ico.buyTicko(100 * 1e6);
    }

    function test_RevertWhen_BuyZeroAmount() public {
        vm.expectRevert(TickoICO.InvalidPurchaseAmount.selector);
        vm.prank(buyer1);
        ico.buyTicko(0);
    }

    function test_RevertWhen_BuyMoreThanAvailable() public {
        // Buy most of allocation
        vm.prank(buyer1);
        ico.buyTicko(1_999_000 * 1e6); // Leave only 500 TICKO

        // Try to buy 1000 TICKO (2000 USDT)
        vm.expectRevert(TickoICO.InsufficientTickoAvailable.selector);
        vm.prank(buyer2);
        ico.buyTicko(2000 * 1e6);
    }

    // ===========================
    // FINALIZATION TESTS
    // ===========================

    function test_AutoFinalize() public {
        // Buy entire allocation - should auto-finalize
        vm.prank(buyer1);
        ico.buyTicko(2_000_000 * 1e6);

        assertTrue(ico.finalized(), "ICO should be finalized");
        assertGt(lottery.jackpotBalance(), 0, "Lottery should have jackpot seeded");
    }

    function test_ManualFinalize() public {
        // Buy entire allocation
        vm.prank(buyer1);
        ico.buyTicko(2_000_000 * 1e6);

        // Already auto-finalized, manual finalize should revert
        vm.expectRevert(TickoICO.ICOAlreadyFinalized.selector);
        ico.finalize();
    }

    function test_RevertWhen_FinalizeNotSoldOut() public {
        // Buy only half
        vm.prank(buyer1);
        ico.buyTicko(1_000_000 * 1e6);

        vm.expectRevert(TickoICO.ICONotSoldOut.selector);
        ico.finalize();
    }

    function test_FinalizeSeedsLottery() public {
        uint256 totalUsdtSpent = 2_000_000 * 1e6; // 2M USDT

        vm.prank(buyer1);
        ico.buyTicko(totalUsdtSpent);

        assertEq(
            lottery.jackpotBalance(),
            totalUsdtSpent,
            "Lottery jackpot should equal total USDT raised"
        );
    }

    // ===========================
    // VIEW FUNCTION TESTS
    // ===========================

    function test_RemainingTicko() public {
        assertEq(ico.remainingTicko(), 1_000_000 * 1e18, "Initially all TICKO available");

        vm.prank(buyer1);
        ico.buyTicko(1000 * 1e6); // Buy 500 TICKO

        assertEq(ico.remainingTicko(), 999_500 * 1e18, "Remaining should decrease");
    }

    function test_TotalRaised() public {
        vm.prank(buyer1);
        ico.buyTicko(1000 * 1e6); // 1000 USDT

        assertEq(ico.totalRaised(), 1000 * 1e6, "Total raised should be 1000 USDT");
    }

    function test_CalculateTickoAmount() public view {
        assertEq(ico.calculateTickoAmount(1000 * 1e6), 500 * 1e18);
        assertEq(ico.calculateTickoAmount(2 * 1e6), 1 * 1e18);
    }

    function test_CalculateUsdtCost() public view {
        assertEq(ico.calculateUsdtCost(500 * 1e18), 1000 * 1e6);
        assertEq(ico.calculateUsdtCost(1 * 1e18), 2 * 1e6);
    }

    function test_GetICOStatus() public {
        (uint256 totalSold, uint256 remaining, bool finalized, uint256 percentSold) = ico
            .getIcoStatus();

        assertEq(totalSold, 0);
        assertEq(remaining, 1_000_000 * 1e18);
        assertEq(finalized, false);
        assertEq(percentSold, 0);

        // Buy 50%
        vm.prank(buyer1);
        ico.buyTicko(1_000_000 * 1e6);

        (totalSold, remaining, finalized, percentSold) = ico.getIcoStatus();

        assertEq(totalSold, 500_000 * 1e18);
        assertEq(remaining, 500_000 * 1e18);
        assertEq(finalized, false);
        assertEq(percentSold, 5000); // 50% in basis points
    }
}
