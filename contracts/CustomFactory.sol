// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {CustomPool} from "./CustomPool.sol";

contract CustomFactory {
    address public feeTo;
    address public feeSetter;

    mapping(address => mapping(address => address)) public getPool;
    address[] public allPools;

    error IdenticalAddresses();
    error ZeroAddress();
    error PoolExists();

    event PoolCreated(address indexed token0, address indexed token1, address pool, uint256 poolid);

    constructor(address feeSetter_) {
        if (feeSetter_ == address(0)) revert ZeroAddress();
        feeSetter = feeSetter_;
    }

    function allPoolsLength() external view returns (uint256) {
        return allPools.length;
    }
}

