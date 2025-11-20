// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test, console} from "forge-std/Test.sol";
import {TickoPresale} from "../src/TickoPresale.sol";
import {TickoToken} from "../src/TickoToken.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {PythStructs} from "@pythnetwork/pyth-sdk-solidity/PythStructs.sol";

contract MockPyth {
    uint256 public updateFee = 0.001 ether;

    PythStructs.Price private mockPrice;

    function setMockPrice(int64 price, uint64 conf, int32 expo, uint publishTime) external {
        mockPrice = PythStructs.Price({
            price: price,
            conf: conf,
            expo: expo,
            publishTime: publishTime
        });
    }

    function getUpdateFee(bytes[] calldata) external view returns (uint256) {
        return updateFee;
    }

    function updatePriceFeeds(bytes[] calldata) external payable {
        require(msg.value >= updateFee, "Insufficient fee");
    }

    function getPriceNoOlderThan(bytes32, uint) external view returns (PythStructs.Price memory) {
        return mockPrice;
    }
}

contract MockUSDT is IERC20 {
    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;
    uint256 private _totalSupply;

    constructor() {
        _totalSupply = 1000000 * 1e6;
        _balances[msg.sender] = _totalSupply;
    }

    function totalSupply() external view override returns (uint256) {
        return _totalSupply;
    }

    function balanceOf(address account) external view override returns (uint256) {
        return _balances[account];
    }

    function transfer(address to, uint256 amount) external override returns (bool) {
        _balances[msg.sender] -= amount;
        _balances[to] += amount;
        return true;
    }

    function allowance(address owner, address spender) external view override returns (uint256) {
        return _allowances[owner][spender];
    }

    function approve(address spender, uint256 amount) external override returns (bool) {
        _allowances[msg.sender][spender] = amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external override returns (bool) {
        _allowances[from][msg.sender] -= amount;
        _balances[from] -= amount;
        _balances[to] += amount;
        return true;
    }
}

contract TickoPresaleTest is Test {
    TickoPresale public presale;
    TickoToken public ticko;
    MockUSDT public usdt;
    MockPyth public pyth;

    address public dexLiquidity = address(0x1);
    address public ecosystem = address(0x2);
    address public buyer = address(0x3);

    bytes32 public constant ETH_USD_PRICE_FEED_ID =
        0xff61491a931112ddf1bd8147cd1b641375f79f5825126d665480874634fd0ace;

    function setUp() public {
        // Deploy mock contracts
        usdt = new MockUSDT();
        pyth = new MockPyth();

        // Deploy TICKO token
        ticko = new TickoToken(address(this), dexLiquidity, ecosystem);

        // Deploy presale
        presale = new TickoPresale(
            address(ticko),
            address(usdt),
            address(pyth),
            ETH_USD_PRICE_FEED_ID
        );

        // Transfer presale allocation to presale contract
        ticko.transfer(address(presale), 10_000_000 * 1e18);

        // Setup buyer with USDT
        usdt.transfer(buyer, 100000 * 1e6);
        vm.deal(buyer, 100 ether);
    }

    function testPriceConversion_ETH3000() public {
        // Test: ETH = $3000, expo = -8
        // Expected USDT price = 0.0005 ETH * $3000 = $1.50 = 1500000 (6 decimals)

        pyth.setMockPrice(
            300000000000, // 3000 * 10^8
            100000000,    // $1 confidence
            -8,
            block.timestamp
        );

        uint256 usdtPrice = presale.getCurrentUsdtPrice();

        assertEq(usdtPrice, 1500000, "Price should be $1.50 (1500000)");
    }

    function testPriceConversion_ETH10000() public {
        // Test: ETH = $10,000, expo = -8
        // Expected USDT price = 0.0005 ETH * $10,000 = $5.00 = 5000000

        pyth.setMockPrice(
            1000000000000, // 10000 * 10^8
            100000000,     // $1 confidence
            -8,
            block.timestamp
        );

        uint256 usdtPrice = presale.getCurrentUsdtPrice();

        assertEq(usdtPrice, 5000000, "Price should be $5.00 (5000000)");
    }

    function testPriceConversion_ETH1000() public {
        // Test: ETH = $1,000, expo = -8
        // Expected USDT price = 0.0005 ETH * $1,000 = $0.50 = 500000

        pyth.setMockPrice(
            100000000000, // 1000 * 10^8
            100000000,    // $1 confidence
            -8,
            block.timestamp
        );

        uint256 usdtPrice = presale.getCurrentUsdtPrice();

        assertEq(usdtPrice, 500000, "Price should be $0.50 (500000)");
    }

    function testPriceConversion_HighConfidence() public {
        // Test: High confidence interval should revert when buying
        // MAX_CONFIDENCE_INTERVAL = 1e9 ($10 with expo -8)
        // Note: getCurrentUsdtPrice() doesn't check confidence, only buyWithUSDT does

        pyth.setMockPrice(
            300000000000,  // 3000 * 10^8
            2000000000,    // $20 confidence (exceeds MAX of 1e9 = $10)
            -8,
            block.timestamp
        );

        vm.startPrank(buyer);
        usdt.approve(address(presale), 1500000);

        bytes[] memory priceUpdateData = new bytes[](0);
        vm.expectRevert(TickoPresale.PriceConfidenceTooLow.selector);
        presale.buyWithUSDT{value: 0.001 ether}(1500000, priceUpdateData);

        vm.stopPrank();
    }

    function testBuyWithUSDT_ValidPrice() public {
        // Setup: ETH = $3000
        pyth.setMockPrice(
            300000000000,
            100000000,
            -8,
            block.timestamp
        );

        vm.startPrank(buyer);

        // Approve USDT
        usdt.approve(address(presale), 1500000); // $1.50

        // Buy with USDT (need to send ETH for price update fee)
        bytes[] memory priceUpdateData = new bytes[](0);
        presale.buyWithUSDT{value: 0.001 ether}(1500000, priceUpdateData);

        vm.stopPrank();

        // Verify purchase
        (uint256 purchased, bool claimed) = presale.getUserInfo(buyer);
        assertEq(purchased, 1e18, "Should have purchased 1 TICKO");
        assertEq(claimed, false, "Should not be claimed yet");
    }

    function testBuyWithETH() public {
        vm.startPrank(buyer);

        // Buy with ETH: 0.0005 ETH per TICKO
        presale.buyWithETH{value: 0.001 ether}();

        vm.stopPrank();

        // Verify purchase
        (uint256 purchased, bool claimed) = presale.getUserInfo(buyer);
        assertEq(purchased, 2e18, "Should have purchased 2 TICKO");
        assertEq(claimed, false, "Should not be claimed yet");
    }

    function testClaimTokens_BeforePresaleEnd() public {
        // Buy some tokens
        vm.startPrank(buyer);
        presale.buyWithETH{value: 0.001 ether}();

        // Try to claim before presale ends
        vm.expectRevert();
        presale.claimTokens();

        vm.stopPrank();
    }

    function testEndPresaleAndClaim() public {
        // Buy some tokens
        vm.prank(buyer);
        presale.buyWithETH{value: 0.001 ether}();

        // End presale (as owner)
        presale.endPresale();

        // Now buyer can claim
        vm.prank(buyer);
        presale.claimTokens();

        // Verify tokens received
        assertEq(ticko.balanceOf(buyer), 2e18, "Buyer should have 2 TICKO");
    }

    function testPresaleStatus() public {
        (
            uint256 totalSold,
            uint256 remaining,
            bool ended,
            uint256 percentSold
        ) = presale.getPresaleStatus();

        assertEq(totalSold, 0, "No tokens sold initially");
        assertEq(remaining, 10_000_000 * 1e18, "All tokens available");
        assertEq(ended, false, "Presale not ended");
        assertEq(percentSold, 0, "0% sold");
    }

    function testCalculatePriceExamples() public view {
        console.log("=== Price Conversion Test Examples ===");
        console.log("");
        console.log("TICKO ETH Price: 0.0005 ETH");
        console.log("");
        console.log("Example 1: ETH = $3,000");
        console.log("  Expected: 0.0005 * 3000 = $1.50 per TICKO");
        console.log("  USDT format (6 decimals): 1,500,000");
        console.log("");
        console.log("Example 2: ETH = $10,000");
        console.log("  Expected: 0.0005 * 10000 = $5.00 per TICKO");
        console.log("  USDT format (6 decimals): 5,000,000");
        console.log("");
        console.log("Example 3: ETH = $1,000");
        console.log("  Expected: 0.0005 * 1000 = $0.50 per TICKO");
        console.log("  USDT format (6 decimals): 500,000");
    }
}
