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

    event PoolCreated(address indexed token0, address indexed token1, address pool, uint256 poolId);

    constructor(address feeSetter_) {
        if (feeSetter_ == address(0)) revert ZeroAddress();
        feeSetter = feeSetter_;
    }

    function allPoolsLength() external view returns (uint256) {
        return allPools.length;
    }

    function createPool(address tokenA, address tokenB) external returns (address pool) {
        if (tokenA == tokenB) revert IdenticalAddresses();
        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        if (token0 == address(0)) revert ZeroAddress();
        if (getPool[token0][token1] != address(0)) revert PoolExists();
        bytes32 salt = keccak256(abi.encodePacked(token0, token1));
        pool = address(new CustomPool{salt: salt}());
        CustomPool(pool).initialize(token0, token1);
        getPool[token0][token1] = pool;
        getPool[token1][token0] = pool;
        allPools.push(pool);
        emit PoolCreated(token0, token1, pool, allPools.length - 1);
    }
}

