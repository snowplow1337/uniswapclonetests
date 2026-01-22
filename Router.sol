// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./Exchange.sol";
import "./Factory.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract Router is Ownable {
    using SafeERC20 for IERC20;
    
    address public factory;
    address public WETH;
    
    event PairCreated(address indexed token0, address indexed token1, address pair, uint256);
    
    constructor(address _factory, address _WETH) {
        require(_factory != address(0), "Router: INVALID_FACTORY_ADDRESS");
        require(_WETH != address(0), "Router: INVALID_WETH_ADDRESS");
        factory = _factory;
        WETH = _WETH;
    }
    
    // Add liquidity to a pair
    function addLiquidity(
        address tokenA,
        address tokenB,
        uint256 amountADesired,
        uint256 amountBDesired,
        uint256 amountAMin,
        uint256 amountBMin,
        address to,
        uint256 deadline
    ) external returns (uint256 amountA, uint256 amountB, uint256 liquidity) {
        require(deadline >= block.timestamp, "Router: EXPIRED");
        
        // Create pair if it doesn't exist yet
        address pair = Factory(factory).getPair(tokenA, tokenB);
        if (pair == address(0)) {
            pair = Factory(factory).createPair(tokenA, tokenB);
        }
        
        Exchange exchange = Exchange(pair);
        (amountA, amountB, liquidity) = exchange.addLiquidity(
            amountADesired,
            amountBDesired,
            amountAMin,
            amountBMin,
            to,
            deadline
        );
    }
    
    // Remove liquidity from a pair
    function removeLiquidity(
        address tokenA,
        address tokenB,
        uint256 liquidity,
        uint256 amountAMin,
        uint256 amountBMin,
        address to,
        uint256 deadline
    ) external returns (uint256 amountA, uint256 amountB) {
        require(deadline >= block.timestamp, "Router: EXPIRED");
        
        address pair = Factory(factory).getPair(tokenA, tokenB);
        require(pair != address(0), "Router: NO_PAIR");
        
        Exchange exchange = Exchange(pair);
        (amountA, amountB) = exchange.removeLiquidity(
            liquidity,
            amountAMin,
            amountBMin,
            to,
            deadline
        );
    }
    
    // Swap tokens
    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts) {
        require(deadline >= block.timestamp, "Router: EXPIRED");
        require(path.length >= 2, "Router: INVALID_PATH");
        
        amounts = new uint256[](path.length);
        amounts[0] = amountIn;
        
        // Perform the swap through each pair in the path
        for (uint i = 0; i < path.length - 1; i++) {
            address token0 = path[i];
            address token1 = path[i + 1];
            
            address pair = Factory(factory).getPair(token0, token1);
            require(pair != address(0), "Router: NO_PAIR");
            
            Exchange exchange = Exchange(pair);
            
            if (i == path.length - 2) {
                // Last swap
                amounts[i + 1] = exchange.swap(
                    0,
                    amounts[i],
                    to,
                    ""
                );
            } else {
                // Intermediate swaps
                amounts[i + 1] = exchange.swap(
                    0,
                    amounts[i],
                    address(this),
                    ""
                );
            }
        }
        
        require(amounts[amounts.length - 1] >= amountOutMin, "Router: INSUFFICIENT_OUTPUT_AMOUNT");
    }
    
    // Swap tokens for ETH
    function swapExactTokensForETH(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts) {
        require(deadline >= block.timestamp, "Router: EXPIRED");
        require(path.length >= 2, "Router: INVALID_PATH");
        
        amounts = new uint256[](path.length);
        amounts[0] = amountIn;
        
        // Perform the swap through each pair in the path
        for (uint i = 0; i < path.length - 1; i++) {
            address token0 = path[i];
            address token1 = path[i + 1];
            
            address pair = Factory(factory).getPair(token0, token1);
            require(pair != address(0), "Router: NO_PAIR");
            
            Exchange exchange = Exchange(pair);
            
            if (i == path.length - 2) {
                // Last swap
                amounts[i + 1] = exchange.swap(
                    0,
                    amounts[i],
                    to,
                    ""
                );
            } else {
                // Intermediate swaps
                amounts[i + 1] = exchange.swap(
                    0,
                    amounts[i],
                    address(this),
                    ""
                );
            }
        }
        
        require(amounts[amounts.length - 1] >= amountOutMin, "Router: INSUFFICIENT_OUTPUT_AMOUNT");
    }
    
    // Swap ETH for tokens
    function swapExactETHForTokens(
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external payable returns (uint256[] memory amounts) {
        require(deadline >= block.timestamp, "Router: EXPIRED");
        require(path.length >= 2, "Router: INVALID_PATH");
        
        // Wrap ETH to WETH
        IWETH(WETH).deposit{value: msg.value}();
        
        amounts = new uint256[](path.length);
        amounts[0] = msg.value;
        
        // Perform the swap through each pair in the path
        for (uint i = 0; i < path.length - 1; i++) {
            address token0 = path[i];
            address token1 = path[i + 1];
            
            address pair = Factory(factory).getPair(token0, token1);
            require(pair != address(0), "Router: NO_PAIR");
            
            Exchange exchange = Exchange(pair);
            
            if (i == path.length - 2) {
                // Last swap
                amounts[i + 1] = exchange.swap(
                    0,
                    amounts[i],
                    to,
                    ""
                );
            } else {
                // Intermediate swaps
                amounts[i + 1] = exchange.swap(
                    0,
                    amounts[i],
                    address(this),
                    ""
                );
            }
        }
        
        require(amounts[amounts.length - 1] >= amountOutMin, "Router: INSUFFICIENT_OUTPUT_AMOUNT");
    }
    
    // Get the amount of tokens that would be received for a given amount of input
    function getAmountsOut(uint256 amountIn, address[] calldata path) external view returns (uint256[] memory amounts) {
        require(path.length >= 2, "Router: INVALID_PATH");
        
        amounts = new uint256[](path.length);
        amounts[0] = amountIn;
        
        for (uint i = 0; i < path.length - 1; i++) {
            address token0 = path[i];
            address token1 = path[i + 1];
            
            address pair = Factory(factory).getPair(token0, token1);
            require(pair != address(0), "Router: NO_PAIR");
            
            Exchange exchange = Exchange(pair);
            
            // Get the amount out for this step
            amounts[i + 1] = exchange.getAmountOut(
                amounts[i],
                exchange.reserve0(),
                exchange.reserve1()
            );
        }
    }
    
    // Helper function to get the current price of token1 in terms of token0
    function getPrice(address token0, address token1) external view returns (uint256 price) {
        address pair = Factory(factory).getPair(token0, token1);
        require(pair != address(0), "Router: NO_PAIR");
        
        Exchange exchange = Exchange(pair);
        price = exchange.reserve1() * 10**18 / exchange.reserve0();
    }
}