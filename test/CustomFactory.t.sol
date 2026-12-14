//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {CustomFactory} from "../contracts/CustomFactory.sol";
import {CustomPool} from "../contracts/CustomPool.sol";
import {MockToken} from "./mocks/MockToken.sol";

contract CustomFactoryTest is Test {
    CustomFactory factory;
    address tokenA;
    address tokenB;

    address feeSetter = makeAddr("feeSetter");

    function setUp() public {
        factory = new CustomFactory(feeSetter);
        tokenA = address(new MockToken("TokenA", "TKA"));
        tokenB = address(new MockToken("TokenB", "TKB"));
    }

    function test_CreatorPool_SavesPool() public {
        address pool = factory.createPool(tokenA, tokenB);
        assertEq(factory.getPool(tokenA, tokenB), pool);
        assertEq(factory.getPool(tokenB, tokenA), pool);
        assertEq(factory.allPools(0), pool);
        assertEq(factory.allPoolsLength(), 1);
    }

    function test_CreatePool_SortsTokens() public {
        address pool = factory.createPool(tokenB, tokenA);
        (address small, address big) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        assertEq(CustomPool(pool).token0(), small);
        assertEq(CustomPool(pool).token1(), big);
    }

    function test_RevertWhen_IdenticalAddresses() public {
        vm.expectRevert(CustomFactory.IdenticalAddresses.selector);
        factory.createPool(tokenA, tokenA);
    }

    function test_RevertWhen_ZeroAddress() public {
        vm.expectRevert(CustomFactory.ZeroAddress.selector);
        factory.createPool(tokenA, address(0));
    }

    function test_RevertWhen_PoolExists() public {
        factory.createPool(tokenA, tokenB);
        vm.expectRevert(CustomFactory.PoolExists.selector);
        factory.createPool(tokenB, tokenA);
    }
}

