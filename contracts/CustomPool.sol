// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {CustomLPToken} from "./CustomLPToken.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

contract CustomPool is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant MINIMUM_LIQUIDITY = 1000;
    uint256 private constant FEE_DENOMINATOR = 10_000;
    uint256 private constant BASE_FEE_BPS = 20;
    uint256 private constant MID_IMPACT_PCT = 5;
    uint256 private constant HIGH_IMPACT_PCT = 10;
    uint256 private constant MID_EXTRA_FEE_BPS = 30;
    uint256 private constant HIGH_EXTRA_FEE_BPS = 80;
    uint256 private constant PRICE_SCALE = 1e18;
    address private constant DEAD = address(0xdead);

    address public factory;
    address public token0;
    address public token1;
    CustomLPToken public lpToken;
    uint112 private reserve0;
    uint112 private reserve1;
    uint32 private blockTimestampLast;
    uint256 public price0CumulativeLast;
    uint256 public price1CumulativeLast;

    error NotFactory();
    error AlreadyInitialized();
    error ZeroAddress();
    error Overflow();
    error InsufficientLiquidity();
    error InvalidToken();
    error InsufficientInputAmount();
    error InsufficientOutputAmount();
    error InvariantViolated();

    constructor() {
        factory = msg.sender;
    }

    ///@notice Links the pool to two tokens and deploys its LP token. Factory only, once.
    function initialize(address token0_, address token1_) external {
        if (msg.sender != factory) revert NotFactory();
        if (address(lpToken) != address(0)) revert AlreadyInitialized();
        if (token0_ == address(0) || token1_ == address(0)) revert ZeroAddress();
        token0 = token0_;
        token1 = token1_;
        lpToken = new CustomLPToken("CustomLPToken", "CLPT");
    }

    function getReserves() external view returns (uint112 _reserve0, uint112 _reserve1, uint32 _blockTimestampLast) {
        _reserve0 = reserve0;
        _reserve1 = reserve1;
        _blockTimestampLast = blockTimestampLast;
    }

    function addLiquidity(uint256 amount0Desired, uint256 amount1Desired, address to)
        external
        nonReentrant
        returns (uint256 liquidity)
    {
        uint256 supply = lpToken.totalSupply();
        uint256 deposit0;
        uint256 deposit1;
        if (supply == 0) {
            deposit0 = amount0Desired;
            deposit1 = amount1Desired;
        } else {
            uint256 amount1Optimal = (amount0Desired * uint256(reserve1)) / uint256(reserve0);
            if (amount1Optimal <= amount1Desired) {
                deposit0 = amount0Desired;
                deposit1 = amount1Optimal;
            } else {
                deposit0 = (amount1Desired * uint256(reserve0)) / uint256(reserve1);
                deposit1 = amount1Desired;
            }
        }

        IERC20(token0).safeTransferFrom(msg.sender, address(this), deposit0);
        IERC20(token1).safeTransferFrom(msg.sender, address(this), deposit1);
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        uint256 amount0 = balance0 - uint256(reserve0);
        uint256 amount1 = balance1 - uint256(reserve1);

        if (supply == 0) {
            uint256 root = Math.sqrt(amount0 * amount1);

            if (root <= MINIMUM_LIQUIDITY) revert InsufficientLiquidity();
            liquidity = root - MINIMUM_LIQUIDITY;
        } else {
            uint256 liquidity0 = (amount0 * supply) / uint256(reserve0);
            uint256 liquidity1 = (amount1 * supply) / uint256(reserve1);

            liquidity = Math.min(liquidity0, liquidity1);
            if (liquidity == 0) revert InsufficientLiquidity();
        }

        _update(balance0, balance1);
        if (supply == 0) lpToken.mint(DEAD, MINIMUM_LIQUIDITY);
        lpToken.mint(to, liquidity);
    }

    function removeLiquidity(uint256 liquidity, address to)
        external
        nonReentrant
        returns (uint256 amount0, uint256 amount1)
    {
        uint256 supply = lpToken.totalSupply();
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        amount0 = (liquidity * balance0 / supply);
        amount1 = (liquidity * balance1 / supply);
        if (amount0 == 0 || amount1 == 0) revert InsufficientLiquidity();
        lpToken.burn(msg.sender, liquidity);
        _update(balance0 - amount0, balance1 - amount1);
        IERC20(token0).safeTransfer(to, amount0);
        IERC20(token1).safeTransfer(to, amount1);
    }

    function swap(uint256 amount0Out, uint256 amount1Out, address to) external nonReentrant {
        if (amount0Out == 0 && amount1Out == 0) revert InsufficientOutputAmount();
        uint112 reserve0_ = reserve0;
        uint112 reserve1_ = reserve1;
        if (amount0Out >= reserve0_ || amount1Out >= reserve1_) revert InsufficientLiquidity();
        if (amount0Out > 0) IERC20(token0).safeTransfer(to, amount0Out);
        if (amount1Out > 0) IERC20(token1).safeTransfer(to, amount1Out);
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));

        uint256 amount0In = 0;
        uint256 amount1In = 0;
        if (balance0 > uint256(reserve0_) - amount0Out) amount0In = balance0 - (uint256(reserve0_) - amount0Out);
        if (balance1 > uint256(reserve1_) - amount1Out) amount1In = balance1 - (uint256(reserve1_) - amount1Out);
        if (amount0In == 0 && amount1In == 0) revert InsufficientInputAmount();

        if (!_checkInvariant(balance0, balance1, amount0In, amount1In, reserve0_, reserve1_)) {
            revert InvariantViolated();
        }
        _update(balance0, balance1);
    }

    function getAmountOut(address tokenIn, uint256 amountIn) external view returns (uint256 amountOut) {
        if (amountIn == 0) revert InsufficientInputAmount();
        uint256 reserveIn;
        uint256 reserveOut;
        if (tokenIn == token0) {
            reserveIn = uint256(reserve0);
            reserveOut = uint256(reserve1);
        } else if (tokenIn == token1) {
            reserveIn = uint256(reserve1);
            reserveOut = uint256(reserve0);
        } else {
            revert InvalidToken();
        }

        if (reserveIn == 0 || reserveOut == 0) revert InsufficientLiquidity();
        uint256 fee = Math.ceilDiv(amountIn * _feeBps(amountIn, reserveIn), FEE_DENOMINATOR);
        uint256 amountInAfterFee = amountIn - fee;
        amountOut = (amountInAfterFee * reserveOut) / (reserveIn + amountInAfterFee);
    }

    function _feeBps(uint256 amountIn, uint256 reserveIn) private pure returns (uint256) {
        if (amountIn * 100 > reserveIn * HIGH_IMPACT_PCT) return BASE_FEE_BPS + HIGH_EXTRA_FEE_BPS;
        if (amountIn * 100 > reserveIn * MID_IMPACT_PCT) return BASE_FEE_BPS + MID_EXTRA_FEE_BPS;
        return BASE_FEE_BPS;
    }

    function _checkInvariant(
        uint256 balance0,
        uint256 balance1,
        uint256 amount0In,
        uint256 amount1In,
        uint112 reserve0_,
        uint112 reserve1_
    ) internal pure returns (bool) {
        uint256 fee0 = Math.ceilDiv(amount0In * _feeBps(amount0In, uint256(reserve0_)), FEE_DENOMINATOR);
        uint256 fee1 = Math.ceilDiv(amount1In * _feeBps(amount1In, uint256(reserve1_)), FEE_DENOMINATOR);
        uint256 adjusted0 = balance0 - fee0;
        uint256 adjusted1 = balance1 - fee1;
        return adjusted0 * adjusted1 >= uint256(reserve0_) * uint256(reserve1_);
    }

    function _update(uint256 balance0, uint256 balance1) private {
        if (balance0 > type(uint112).max || balance1 > type(uint112).max) revert Overflow();
        // casting to 'uint32' is safe because wrap in year 2106 is expected , as in Uniswap v2
        // forge-lint: disable-next-line(unsafe-typecast)
        uint32 blockTimestamp = uint32(block.timestamp);
        uint32 timeElapced;
        unchecked {
            timeElapced = blockTimestamp - blockTimestampLast;
        }
        if (timeElapced > 0 && reserve0 != 0 && reserve1 != 0) {
            price0CumulativeLast += (uint256(reserve1) * PRICE_SCALE) * uint256(timeElapced) / uint256(reserve0);
            price1CumulativeLast += (uint256(reserve0) * PRICE_SCALE) * uint256(timeElapced) / uint256(reserve1);
        }

        // casting to 'uint112' is safe because both balances are checked above
        // forge-lint: disable-next-line(unsafe-typecast)
        reserve0 = uint112(balance0);
        // forge-lint: disable-next-line(unsafe-typecast)
        reserve1 = uint112(balance1);
        blockTimestampLast = blockTimestamp;
    }
}
