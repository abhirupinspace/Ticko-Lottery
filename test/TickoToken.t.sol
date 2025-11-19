// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {TickoToken} from "../src/TickoToken.sol";

contract TickoTokenTest is Test {
    TickoToken public token;

    address public icoAddress = makeAddr("ico");
    address public founderAddress = makeAddr("founder");
    address public daoAddress = makeAddr("dao");
    address public user = makeAddr("user");

    function setUp() public {
        token = new TickoToken(icoAddress, founderAddress, daoAddress);
    }

    // ===========================
    // DEPLOYMENT TESTS
    // ===========================

    function test_Deployment() public view {
        assertEq(token.name(), "Ticko", "Token name should be Ticko");
        assertEq(token.symbol(), "TICKO", "Token symbol should be TICKO");
        assertEq(token.decimals(), 18, "Token should have 18 decimals");
        assertEq(token.totalSupply(), 2_000_000 * 1e18, "Total supply should be 2M");
    }

    function test_InitialDistribution() public view {
        assertEq(
            token.balanceOf(icoAddress),
            1_000_000 * 1e18,
            "ICO should receive 1M tokens"
        );
        assertEq(
            token.balanceOf(founderAddress),
            500_000 * 1e18,
            "Founder should receive 500k tokens"
        );
        assertEq(
            token.balanceOf(daoAddress),
            500_000 * 1e18,
            "DAO should receive 500k tokens"
        );
    }

    function test_RevertWhen_DeployWithZeroAddress() public {
        vm.expectRevert("Invalid ICO address");
        new TickoToken(address(0), founderAddress, daoAddress);

        vm.expectRevert("Invalid founder address");
        new TickoToken(icoAddress, address(0), daoAddress);

        vm.expectRevert("Invalid DAO address");
        new TickoToken(icoAddress, founderAddress, address(0));
    }

    // ===========================
    // TRANSFER TESTS
    // ===========================

    function test_Transfer() public {
        vm.prank(icoAddress);
        require(token.transfer(user, 1000 * 1e18), "Transfer failed");

        assertEq(token.balanceOf(user), 1000 * 1e18, "User should receive tokens");
        assertEq(
            token.balanceOf(icoAddress),
            999_000 * 1e18,
            "ICO balance should decrease"
        );
    }

    function testFuzz_Transfer(uint96 amount) public {
        amount = uint96(bound(amount, 0, 1_000_000 * 1e18));

        vm.prank(icoAddress);
        require(token.transfer(user, amount), "Transfer failed");

        assertEq(token.balanceOf(user), amount);
    }

    // ===========================
    // VOTING/SNAPSHOT TESTS
    // ===========================

    function test_Delegation() public {
        // Delegate voting power
        vm.prank(icoAddress);
        token.delegate(icoAddress);

        assertEq(
            token.getVotes(icoAddress),
            1_000_000 * 1e18,
            "Delegated votes should equal balance"
        );
    }

    function test_GetPastVotes() public {
        // Delegate first
        vm.prank(icoAddress);
        token.delegate(icoAddress);

        // Mine a block
        vm.roll(block.number + 1);

        // Check past votes
        uint256 pastVotes = token.getPastVotes(icoAddress, block.number - 1);
        assertEq(pastVotes, 1_000_000 * 1e18, "Past votes should be recorded");
    }

    function test_GetPastTotalSupply() public {
        uint256 currentBlock = block.number;

        // Mine a block
        vm.roll(currentBlock + 1);

        // Check past total supply
        uint256 pastSupply = token.getPastTotalSupply(currentBlock);
        assertEq(pastSupply, 2_000_000 * 1e18, "Past total supply should be 2M");
    }

    // ===========================
    // PERMIT TESTS (ERC20Permit)
    // ===========================

    function test_Permit() public {
        uint256 privateKey = 0xA11CE;
        address owner = vm.addr(privateKey);

        // Give owner some tokens
        vm.prank(icoAddress);
        require(token.transfer(owner, 1000 * 1e18), "Transfer failed");

        // Create permit
        uint256 deadline = block.timestamp + 1 hours;
        uint256 value = 500 * 1e18;

        bytes32 structHash = keccak256(
            abi.encode(
                keccak256(
                    "Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"
                ),
                owner,
                user,
                value,
                token.nonces(owner),
                deadline
            )
        );

        bytes32 digest = keccak256(
            abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash)
        );

        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);

        // Execute permit
        token.permit(owner, user, value, deadline, v, r, s);

        assertEq(token.allowance(owner, user), value, "Allowance should be set via permit");
    }
}
