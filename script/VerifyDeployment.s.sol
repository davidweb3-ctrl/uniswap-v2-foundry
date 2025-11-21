// SPDX-License-Identifier: MIT
pragma solidity >=0.6.2 <0.9.0;

import "forge-std/Script.sol";
import "../src/interfaces/IUniswapV2Factory.sol";
import "../src/interfaces/IUniswapV2Router02.sol";

/**
 * @title VerifyDeployment
 * @notice 验证 Uniswap V2 合约部署的脚本
 * @dev 用于验证 Factory 和 Router 是否正确部署
 * 
 * 使用方法：
 * export FACTORY_ADDRESS=<factory_address>
 * export ROUTER_ADDRESS=<router_address>
 * forge script script/VerifyDeployment.s.sol:VerifyDeployment --rpc-url http://localhost:8545
 */
contract VerifyDeployment is Script {
    function run() external view {
        address factoryAddress = vm.envAddress("FACTORY_ADDRESS");
        address routerAddress = vm.envAddress("ROUTER_ADDRESS");
        
        console.log("=== Verifying Uniswap V2 Deployment ===\n");
        
        // 验证 Factory
        console.log("Factory Address:", factoryAddress);
        IUniswapV2Factory factory = IUniswapV2Factory(factoryAddress);
        
        address feeToSetter = factory.feeToSetter();
        uint256 allPairsLength = factory.allPairsLength();
        
        console.log("  FeeToSetter:", feeToSetter);
        console.log("  All Pairs Length:", allPairsLength);
        console.log("  ✓ Factory is deployed correctly\n");
        
        // 验证 Router
        console.log("Router Address:", routerAddress);
        IUniswapV2Router02 router = IUniswapV2Router02(routerAddress);
        
        address routerFactory = router.factory();
        address routerWETH = router.WETH();
        
        console.log("  Factory:", routerFactory);
        console.log("  WETH:", routerWETH);
        
        require(routerFactory == factoryAddress, "Router factory mismatch!");
        console.log("  ✓ Router is deployed correctly\n");
        
        console.log("=== Deployment Verification Complete ===");
        console.log("All contracts are deployed and configured correctly!");
    }
}

