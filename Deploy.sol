// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./Token.sol";
import "./Factory.sol";
import "./Router.sol";

contract Deployer {
    Factory public factory;
    Router public router;
    
    constructor() {
        // Deploy the factory contract
        factory = new Factory(address(this));
        
        // Deploy a WETH token (simplified for this example)
        Token weth = new Token("Wrapped Ether", "WETH", 1000000 * 10**18);
        
        // Deploy the router contract
        router = new Router(address(factory), address(weth));
    }
    
    function deployToken(string memory name, string memory symbol, uint256 initialSupply) external returns (Token token) {
        token = new Token(name, symbol, initialSupply);
    }
}