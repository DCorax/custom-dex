//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {CustomPool} from "../contracts/CustomPool.sol";
import {MockToken} from "./mocks/MockToken.sol";
import {EvilToken} from "./mocks/EvilToken.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract CustomPoolTest is Test {
    CustomPool pool;
    address tokenA;
    address tokenB;
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    function setUp() public {
        pool = new CustomPool();
        tokenA = address(new MockToken("Token A", "TKA"));
        tokenB = address(new MockToken("Token B", "TKB"));
    }

    function test_FactoryIsCreator() public view {
        assertEq(pool.factory(), address(this));
    }

    function test_Initialize_SetsTokens() public {
        pool.initialize(tokenA, tokenB);
        assertEq(pool.token0(), tokenA);
        assertEq(pool.token1(), tokenB);
    }

    function test_RevertWhen_NotFactory() public {
        vm.prank(alice);
        vm.expectRevert(CustomPool.NotFactory.selector);
        pool.initialize(tokenA, tokenB);
    }

    function test_RevertWhen_AlreadyInitialized() public {
        pool.initialize(tokenA, tokenB);
        vm.expectRevert(CustomPool.AlreadyInitialized.selector);
        pool.initialize(tokenA, tokenB);
    }

    function test_RevertWhen_ZeroAddress() public {
        vm.expectRevert(CustomPool.ZeroAddress.selector);
        pool.initialize(tokenA, address(0));
    }

    function test_Initialize_LinksLPToken() public {
        pool.initialize(tokenA, tokenB);
        assertEq(pool.lpToken().pool(), address(pool));
    }

    function test_GetReserves_ZeroAfterInitialize() public {
        pool.initialize(tokenA, tokenB);
        (uint112 r0, uint112 r1, uint32 ts) = pool.getReserves();
        assertEq(r0, 0);
        assertEq(r1, 0);
        assertEq(ts, 0);
    }

    function test_AddLiquidity_First() public {
        pool.initialize(tokenA, tokenB);

        MockToken(tokenA).mint(alice, 1_000_000);
        MockToken(tokenB).mint(alice, 4_000_000);

        vm.startPrank(alice);

        MockToken(tokenA).approve(address(pool), 1_000_000);
        MockToken(tokenB).approve(address(pool), 4_000_000);
        uint256 liquidity = pool.addLiquidity(1_000_000, 4_000_000, alice);

        vm.stopPrank();

        assertEq(liquidity, 1_999_000);
        assertEq(pool.lpToken().balanceOf(alice), 1_999_000);

        assertEq(pool.lpToken().balanceOf(address(0xdead)), 1000);

        (uint112 r0, uint112 r1,) = pool.getReserves();
        assertEq(r0, 1_000_000);
        assertEq(r1, 4_000_000);
    }

    function test_RevertWhen_InsufficientLiquidity() public {
        pool.initialize(tokenA, tokenB);
        MockToken(tokenA).mint(alice, 1000);
        MockToken(tokenB).mint(alice, 1000);

        vm.startPrank(alice);

        MockToken(tokenA).approve(address(pool), 1000);
        MockToken(tokenB).approve(address(pool), 1000);
        vm.expectRevert(CustomPool.InsufficientLiquidity.selector);
        pool.addLiquidity(1000, 1000, alice);

        vm.stopPrank();
    }

    function test_AddLiquidity_Second() public {
        pool.initialize(tokenA, tokenB);
        MockToken(tokenA).mint(alice, 1_000_000);
        MockToken(tokenB).mint(alice, 4_000_000);
        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 1_000_000);
        MockToken(tokenB).approve(address(pool), 4_000_000);
        pool.addLiquidity(1_000_000, 4_000_000, alice);
        vm.stopPrank();

        MockToken(tokenA).mint(bob, 100_000);
        MockToken(tokenB).mint(bob, 400_000);

        vm.startPrank(bob);
        MockToken(tokenA).approve(address(pool), 100_000);
        MockToken(tokenB).approve(address(pool), 400_000);
        uint256 liquidity = pool.addLiquidity(100_000, 400_000, bob);
        vm.stopPrank();

        assertEq(liquidity, 200_000);
        assertEq(pool.lpToken().balanceOf(bob), 200_000);
        assertEq(pool.lpToken().totalSupply(), 2_200_000);
        assertEq(pool.lpToken().balanceOf(address(0xdead)), 1000);

        (uint112 r0, uint112 r1,) = pool.getReserves();
        assertEq(r0, 1_100_000);
        assertEq(r1, 4_400_000);
    }

    function test_AddLiquidity_ExtraToken1StaysWithUser() public {
        pool.initialize(tokenA, tokenB);
        MockToken(tokenA).mint(alice, 1_000_000);
        MockToken(tokenB).mint(alice, 4_000_000);
        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 1_000_000);
        MockToken(tokenB).approve(address(pool), 4_000_000);
        pool.addLiquidity(1_000_000, 4_000_000, alice);
        vm.stopPrank();

        MockToken(tokenA).mint(bob, 100_000);
        MockToken(tokenB).mint(bob, 500_000);

        vm.startPrank(bob);
        MockToken(tokenA).approve(address(pool), 100_000);
        MockToken(tokenB).approve(address(pool), 500_000);
        uint256 liquidity = pool.addLiquidity(100_000, 500_000, bob);
        vm.stopPrank();
        assertEq(liquidity, 200_000);

        assertEq(pool.lpToken().balanceOf(bob), 200_000);
        assertEq(MockToken(tokenA).balanceOf(bob), 0);
        assertEq(MockToken(tokenB).balanceOf(bob), 100_000);

        (uint112 r0, uint112 r1,) = pool.getReserves();
        assertEq(r0, 1_100_000);
        assertEq(r1, 4_400_000);
    }

    function test_AddLiquidity_ExtraToken0StaysWithUser() public {
        pool.initialize(tokenA, tokenB);

        MockToken(tokenA).mint(alice, 1_000_000);
        MockToken(tokenB).mint(alice, 4_000_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 1_000_000);
        MockToken(tokenB).approve(address(pool), 4_000_000);
        pool.addLiquidity(1_000_000, 4_000_000, alice);
        vm.stopPrank();

        MockToken(tokenA).mint(bob, 300_000);
        MockToken(tokenB).mint(bob, 400_000);

        vm.startPrank(bob);
        MockToken(tokenA).approve(address(pool), 300_000);
        MockToken(tokenB).approve(address(pool), 400_000);
        uint256 liquidity = pool.addLiquidity(300_000, 400_000, bob);
        vm.stopPrank();
        assertEq(liquidity, 200_000);

        assertEq(pool.lpToken().balanceOf(bob), 200_000);
        assertEq(MockToken(tokenA).balanceOf(bob), 200_000);
        assertEq(MockToken(tokenB).balanceOf(bob), 0);

        (uint112 r0, uint112 r1,) = pool.getReserves();
        assertEq(r0, 1_100_000);
        assertEq(r1, 4_400_000);
    }

    function testFuzz_AddLiquidity_KeepsRecipe(uint256 amount0, uint256 amount1) public {
        amount0 = bound(amount0, 1, 1_000_000_000_000);
        amount1 = bound(amount1, 4, 1_000_000_000_000);

        pool.initialize(tokenA, tokenB);
        MockToken(tokenA).mint(alice, 1_000_000);
        MockToken(tokenB).mint(alice, 4_000_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 1_000_000);
        MockToken(tokenB).approve(address(pool), 4_000_000);
        pool.addLiquidity(1_000_000, 4_000_000, alice);
        vm.stopPrank();

        MockToken(tokenA).mint(bob, amount0);
        MockToken(tokenB).mint(bob, amount1);

        vm.startPrank(bob);
        MockToken(tokenA).approve(address(pool), amount0);
        MockToken(tokenB).approve(address(pool), amount1);
        pool.addLiquidity(amount0, amount1, bob);
        vm.stopPrank();

        uint256 taken0 = amount0 - MockToken(tokenA).balanceOf(bob);
        uint256 taken1 = amount1 - MockToken(tokenB).balanceOf(bob);
        assertTrue(taken0 == amount0 || taken1 == amount1);

        (uint112 r0, uint112 r1,) = pool.getReserves();
        assertApproxEqAbs(uint256(r1), uint256(r0) * 4, 3);
    }

    function test_RemoveLiquidity_ReturnsShare() public {
        pool.initialize(tokenA, tokenB);
        MockToken(tokenA).mint(alice, 1_000_000);
        MockToken(tokenB).mint(alice, 4_000_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 1_000_000);
        MockToken(tokenB).approve(address(pool), 4_000_000);
        pool.addLiquidity(1_000_000, 4_000_000, alice);
        (uint256 got0, uint256 got1) = pool.removeLiquidity(400_000, alice);
        vm.stopPrank();

        assertEq(got0, 200_000);
        assertEq(got1, 800_000);
        assertEq(MockToken(tokenA).balanceOf(alice), 200_000);
        assertEq(MockToken(tokenB).balanceOf(alice), 800_000);
        assertEq(pool.lpToken().balanceOf(alice), 1_599_000);

        (uint112 r0, uint112 r1,) = pool.getReserves();
        assertEq(r0, 800_000);
        assertEq(r1, 3_200_000);
    }

    function test_RevertWhen_RemoveLiquidity_ZeroAmount() public {
        pool.initialize(tokenA, tokenB);

        MockToken(tokenA).mint(alice, 1_000_000);
        MockToken(tokenB).mint(alice, 4_000_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 1_000_000);
        MockToken(tokenB).approve(address(pool), 4_000_000);
        pool.addLiquidity(1_000_000, 4_000_000, alice);
        vm.expectRevert(CustomPool.InsufficientLiquidity.selector);
        pool.removeLiquidity(1, alice);
        vm.stopPrank();
    }

    function test_GetAmountOut_BaseFee() public {
        pool.initialize(tokenA, tokenB);

        MockToken(tokenA).mint(alice, 100_000);
        MockToken(tokenB).mint(alice, 400_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 100_000);
        MockToken(tokenB).approve(address(pool), 400_000);
        pool.addLiquidity(100_000, 400_000, alice);
        vm.stopPrank();
        assertEq(pool.getAmountOut(tokenA, 2_500), 9_737);
        assertEq(pool.getAmountOut(tokenB, 10_000), 2_434);
    }

    function test_GetAmountOut_DynamicFee() public {
        pool.initialize(tokenA, tokenB);

        MockToken(tokenA).mint(alice, 100_000);
        MockToken(tokenB).mint(alice, 400_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 100_000);
        MockToken(tokenB).approve(address(pool), 400_000);
        pool.addLiquidity(100_000, 400_000, alice);
        vm.stopPrank();

        assertEq(pool.getAmountOut(tokenA, 5_000), 19_011);
        assertEq(pool.getAmountOut(tokenA, 7_000), 26_045);
        assertEq(pool.getAmountOut(tokenA, 10_000), 36_198);
        assertEq(pool.getAmountOut(tokenA, 15_000), 51_719);
    }

    function test_Swap_GivesAmountFromBoard() public {
        pool.initialize(tokenA, tokenB);

        MockToken(tokenA).mint(alice, 100_000);
        MockToken(tokenB).mint(alice, 400_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 100_000);
        MockToken(tokenB).approve(address(pool), 400_000);
        pool.addLiquidity(100_000, 400_000, alice);
        vm.stopPrank();

        MockToken(tokenA).mint(bob, 2_500);

        vm.startPrank(bob);
        MockToken(tokenA).transfer(address(pool), 2_500);
        pool.swap(0, 9_737, bob);
        vm.stopPrank();

        assertEq(MockToken(tokenB).balanceOf(bob), 9_737);
        (uint112 r0, uint112 r1,) = pool.getReserves();
        assertEq(r0, 102_500);
        assertEq(r1, 390_263);
    }

    function test_RevertWhen_Swap_AskTooMuch() public {
        pool.initialize(tokenA, tokenB);

        MockToken(tokenA).mint(alice, 100_000);
        MockToken(tokenB).mint(alice, 400_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 100_000);
        MockToken(tokenB).approve(address(pool), 400_000);
        pool.addLiquidity(100_000, 400_000, alice);
        vm.stopPrank();

        MockToken(tokenA).mint(bob, 2_500);

        vm.startPrank(bob);
        MockToken(tokenA).transfer(address(pool), 2_500);
        vm.expectRevert(CustomPool.InvariantViolated.selector);
        pool.swap(0, 9_738, bob);
        vm.stopPrank();
    }

    function test_RevertWhen_Swap_Reentrancy() public {
        EvilToken evil = new EvilToken();
        pool.initialize(tokenA, address(evil));

        MockToken(tokenA).mint(alice, 100_000);
        evil.mint(alice, 400_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 100_000);
        evil.approve(address(pool), 400_000);
        pool.addLiquidity(100_000, 400_000, alice);
        vm.stopPrank();

        MockToken(tokenA).mint(bob, 2_500);

        vm.prank(bob);
        MockToken(tokenA).transfer(address(pool), 2_500);
        evil.setPool(address(pool));

        vm.prank(bob);
        vm.expectRevert(ReentrancyGuard.ReentrancyGuardReentrantCall.selector);
        pool.swap(0, 9_737, bob);
    }

    function test_RevertWhen_Overflow() public {
        pool.initialize(tokenA, tokenB);
        uint256 tooBig = uint256(type(uint112).max) + 1;

        MockToken(tokenA).mint(alice, tooBig);
        MockToken(tokenB).mint(alice, 400_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), tooBig);
        MockToken(tokenB).approve(address(pool), 400_000);
        vm.expectRevert(CustomPool.Overflow.selector);
        pool.addLiquidity(tooBig, 400_000, alice);
        vm.stopPrank();
    }

    function test_Twap_CumulativePricesGrowWithTime() public {
        pool.initialize(tokenA, tokenB);

        MockToken(tokenA).mint(alice, 100_000);
        MockToken(tokenB).mint(alice, 400_000);

        vm.startPrank(alice);
        MockToken(tokenA).approve(address(pool), 100_000);
        MockToken(tokenB).approve(address(pool), 400_000);
        pool.addLiquidity(100_000, 400_000, alice);
        vm.stopPrank();

        assertEq(pool.price0CumulativeLast(), 0);
        assertEq(pool.price1CumulativeLast(), 0);

        vm.warp(block.timestamp + 10);

        MockToken(tokenA).mint(bob, 2_500);

        vm.startPrank(bob);
        MockToken(tokenA).transfer(address(pool), 2_500);
        pool.swap(0, 9_737, bob);
        vm.stopPrank();

        assertEq(pool.price0CumulativeLast(), 40 * 1e18);
        assertEq(pool.price1CumulativeLast(), 25 * 1e17);

        (,, uint32 ts) = pool.getReserves();
        assertEq(ts, 11);
    }
}
