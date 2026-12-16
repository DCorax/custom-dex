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
    address stranger = makeAddr("stranger");
    address treasury = makeAddr("treasury");
    address newSetter = makeAddr("newSetter");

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

    function test_CreatePool_DeterministicAddress() public {
        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        bytes32 salt = keccak256(abi.encodePacked(token0, token1));
        bytes32 codeHash = keccak256(type(CustomPool).creationCode);
        address predicted = vm.computeCreate2Address(salt, codeHash, address(factory));
        address pool = factory.createPool(tokenA, tokenB);
        assertEq(pool, predicted);
    }

    function test_SetFeeTo_ByFeeSetter() public {
        vm.prank(feeSetter);
        factory.setFeeTo(treasury);
        assertEq(factory.feeTo(), treasury);
    }

    function test_RevertWhen_NotFeeSetter_SetFeeTo() public {
        vm.prank(stranger);
        vm.expectRevert(CustomFactory.NotFeeSetter.selector);
        factory.setFeeTo(stranger);
    }

    function test_SetFeeSetter_ByFeeSetter() public {
        vm.prank(feeSetter);
        factory.setFeeSetter(newSetter);
        assertEq(factory.feeSetter(), newSetter);
        vm.prank(feeSetter);
        vm.expectRevert(CustomFactory.NotFeeSetter.selector);
        factory.setFeeTo(treasury);
    }

    function test_RevertWhen_NotFeeSetter_SetFeeSetter() public {
        vm.prank(stranger);
        vm.expectRevert(CustomFactory.NotFeeSetter.selector);
        factory.setFeeSetter(stranger);
    }

    function test_RevertWhen_SetFeeSetter_ZeroAddress() public {
        vm.prank(feeSetter);
        vm.expectRevert(CustomFactory.ZeroAddress.selector);
        factory.setFeeSetter(address(0));
    }

    function test_SetFeeTo_EmitsEvent() public {
        vm.expectEmit(address(factory));
        emit CustomFactory.FeeToUpdated(address(0), treasury);
        vm.prank(feeSetter);
        factory.setFeeTo(treasury);
    }

    function test_SetFeeSetter_EmitsEvent() public {
        vm.expectEmit(address(factory));
        emit CustomFactory.FeeSetterUpdated(feeSetter, newSetter);
        vm.prank(feeSetter);
        factory.setFeeSetter(newSetter);
    }

    function test_CreatePool_EmitsEvent() public {
        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        bytes32 salt = keccak256(abi.encodePacked(token0, token1));
        bytes32 codeHash = keccak256(type(CustomPool).creationCode);
        address predicted = vm.computeCreate2Address(salt, codeHash, address(factory));

        vm.expectEmit(address(factory));
        emit CustomFactory.PoolCreated(token0, token1, predicted, 0);
        factory.createPool(tokenA, tokenB);
    }
}

