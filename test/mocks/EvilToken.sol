//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {CustomPool} from "../../contracts/CustomPool.sol";

contract EvilToken is ERC20 {
    address public pool;

    constructor() ERC20("EvilToken", "EVL") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    function setPool(address pool_) external {
        pool = pool_;
    }

    function transfer(address to, uint256 amount) public override returns (bool) {
        if (pool != address(0)) {
            CustomPool(pool).swap(0, 1, to);
        }
        return super.transfer(to, amount);
    }
}
