//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {CustomFactory} from "../contracts/CustomFactory.sol";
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
}
