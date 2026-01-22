// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract Exchange is Ownable {
    using SafeERC20 for IERC20;
    
    address public factory;
    address public token0;
    address public token1;
    uint256 public reserve0;
    uint256 public reserve1;
    uint256 public liquidity;
    
    uint256 private constant MIN_LIQUIDITY = 10**3;
    uint256 private constant FEE = 30; // 0.3% fee
    
    event Mint(address indexed sender, uint256 amount0, uint256 amount1);
    event Burn(address indexed sender, uint256 amount0, uint256 amount1, address indexed to);
    event Swap(
        address indexed sender,
        uint256 amount0In,
        uint256 amount1In,
        uint256 amount0Out,
        uint256 amount1Out,
        address indexed to
    );
    event Sync(uint256 reserve0, uint256 reserve1);
    
    constructor() {
        factory = msg.sender;
    }
    
    function initialize(address _token0, address _token1) external {
        require(msg.sender == factory, "Exchange: FORBIDDEN");
        token0 = _token0;
        token1 = _token1;
    }
    
    // Function to get the current price of token1 in terms of token0
    function getAmountOut(uint256 amountIn, uint256 reserveIn, uint256 reserveOut) public pure returns (uint256 amountOut) {
        require(amountIn > 0, "Exchange: INSUFFICIENT_INPUT_AMOUNT");
        require(reserveIn > 0 && reserveOut > 0, "Exchange: INSUFFICIENT_LIQUIDITY");
        
        uint256 amountInWithFee = amountIn * (1000 - FEE);
        uint256 numerator = amountInWithFee * reserveOut;
        uint256 denominator = reserveIn * 1000 + amountInWithFee;
        amountOut = numerator / denominator;
    }
    
    // Function to get the current price of token0 in terms of token1
    function getAmountIn(uint256 amountOut, uint256 reserveIn, uint256 reserveOut) public pure returns (uint256 amountIn) {
        require(amountOut > 0, "Exchange: INSUFFICIENT_OUTPUT_AMOUNT");
        require(reserveIn > 0 && reserveOut > 0, "Exchange: INSUFFICIENT_LIQUIDITY");
        
        uint256 numerator = reserveIn * amountOut * 1000;
        uint256 denominator = (reserveOut - amountOut) * (1000 - FEE);
        amountIn = (numerator / denominator) + 1;
    }
    
    // Function to calculate the liquidity that would be minted for a given deposit
    function getLiquidityMinted(uint256 totalSupply, uint256 token0Amount, uint256 reserve0Amount) public pure returns (uint256 liquidity) {
        if (totalSupply == 0) {
            liquidity = sqrt(token0Amount * reserve0Amount) - MIN_LIQUIDITY;
        } else {
            liquidity = (token0Amount * totalSupply) / reserve0Amount;
        }
    }
    
    // Function to calculate the amount of tokens that would be received for a given liquidity
    function getLiquidityBurned(uint256 totalSupply, uint256 liquidity) public pure returns (uint256 token0Amount, uint256 token1Amount) {
        token0Amount = (liquidity * reserve0) / totalSupply;
        token1Amount = (liquidity * reserve1) / totalSupply;
    }
    
    // Add liquidity to the pool
    function addLiquidity(uint256 amount0Desired, uint256 amount1Desired, uint256 amount0Min, uint256 amount1Min, address to, uint256 deadline) external returns (uint256 amount0, uint256 amount1, uint256 liquidity) {
        require(deadline >= block.timestamp, "Exchange: EXPIRED");
        
        // Calculate how much of each token is needed to maintain the current ratio
        if (reserve0 == 0 && reserve1 == 0) {
            amount0 = amount0Desired;
            amount1 = amount1Desired;
            liquidity = getLiquidityMinted(liquidity, amount0, reserve0);
        } else {
            uint256 amount1Optimal = getAmountIn(amount0Desired, reserve0, reserve1);
            if (amount1Optimal <= amount1Desired) {
                require(amount1Optimal >= amount1Min, "Exchange: INSUFFICIENT_OUTPUT_AMOUNT");
                amount0 = amount0Desired;
                amount1 = amount1Optimal;
            } else {
                uint256 amount0Optimal = getAmountIn(amount1Desired, reserve1, reserve0);
                require(amount0Optimal <= amount0Desired, "Exchange: INSUFFICIENT_INPUT_AMOUNT");
                require(amount0Optimal >= amount0Min, "Exchange: INSUFFICIENT_OUTPUT_AMOUNT");
                amount0 = amount0Optimal;
                amount1 = amount1Desired;
            }
            liquidity = getLiquidityMinted(liquidity, amount0, reserve0);
        }
        
        _mint(to, liquidity);
        _update(amount0, amount1, reserve0, reserve1);
        emit Mint(msg.sender, amount0, amount1);
    }
    
    // Remove liquidity from the pool
    function removeLiquidity(uint256 liquidity, uint256 amount0Min, uint256 amount1Min, address to, uint256 deadline) external returns (uint256 amount0, uint256 amount1) {
        require(deadline >= block.timestamp, "Exchange: EXPIRED");
        require(liquidity > 0, "Exchange: INSUFFICIENT_LIQUIDITY");
        
        amount0 = (liquidity * reserve0) / liquidity;
        amount1 = (liquidity * reserve1) / liquidity;
        
        require(amount0 >= amount0Min, "Exchange: INSUFFICIENT_OUTPUT_AMOUNT");
        require(amount1 >= amount1Min, "Exchange: INSUFFICIENT_OUTPUT_AMOUNT");
        
        _burn(msg.sender, liquidity);
        _update(amount0, amount1, reserve0, reserve1);
        emit Burn(msg.sender, amount0, amount1, to);
    }
    
    // Swap tokens
    function swap(uint256 amount0Out, uint256 amount1Out, address to, bytes calldata data) external returns (uint256 amount0In, uint256 amount1In) {
        require(amount0Out > 0 || amount1Out > 0, "Exchange: INSUFFICIENT_OUTPUT_AMOUNT");
        require(to != address(0), "Exchange: INVALID_TO");
        
        if (amount0Out > 0) {
            require(amount1Out == 0, "Exchange: INVALID_OUTPUT_AMOUNT");
            amount1In = getAmountIn(amount0Out, reserve0, reserve1);
            require(amount1In <= amount1Out, "Exchange: EXCESSIVE_INPUT_AMOUNT");
        } else if (amount1Out > 0) {
            require(amount0Out == 0, "Exchange: INVALID_OUTPUT_AMOUNT");
            amount0In = getAmountIn(amount1Out, reserve1, reserve0);
            require(amount0In <= amount0Out, "Exchange: EXCESSIVE_INPUT_AMOUNT");
        }
        
        _update(amount0In, amount1In, reserve0, reserve1);
        emit Swap(msg.sender, amount0In, amount1In, amount0Out, amount1Out, to);
    }
    
    // Update reserves and emit sync event
    function _update(uint256 amount0, uint256 amount1, uint256 reserve0Amount, uint256 reserve1Amount) internal {
        reserve0 = reserve0Amount + amount0;
        reserve1 = reserve1Amount + amount1;
        emit Sync(reserve0, reserve1);
    }
    
    // Internal function to mint liquidity tokens
    function _mint(address to, uint256 liquidity) internal {
        require(liquidity > 0, "Exchange: INSUFFICIENT_LIQUIDITY_MINTED");
        liquidity = liquidity;
        // Minting is handled by the ERC20 implementation in the parent contract
    }
    
    // Internal function to burn liquidity tokens
    function _burn(address from, uint256 liquidity) internal {
        require(liquidity > 0, "Exchange: INSUFFICIENT_LIQUIDITY_BURNED");
        // Burning is handled by the ERC20 implementation in the parent contract
    }
    
    // Helper function to calculate square root (used for liquidity calculation)
    function sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}