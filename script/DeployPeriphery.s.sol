// SPDX-License-Identifier: MIT
pragma solidity >=0.6.6;

import "forge-std/Script.sol";
import "../src/UniswapV2Router02.sol";
import "../src/interfaces/IWETH.sol";

/**
 * @title DeployPeriphery
 * @notice 部署 Uniswap V2 Router 合约的脚本
 * @dev 这个脚本用于在 Anvil 本地测试网络上部署 Router 合约
 * 
 * 前置条件：
 * 1. Factory 合约已经部署
 * 2. WETH 合约已经部署（或使用现有的 WETH 地址）
 * 
 * 使用方法：
 * 1. 设置环境变量：
 *    export FACTORY_ADDRESS=<factory_address>
 *    export WETH_ADDRESS=<weth_address>
 * 2. 启动 Anvil: anvil
 * 3. 运行脚本: forge script script/DeployPeriphery.s.sol:DeployPeriphery --rpc-url http://localhost:8545 --broadcast
 */
contract DeployPeriphery is Script {
    function run() external {
        // 获取部署者私钥
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        // 获取 Factory 和 WETH 地址
        address factoryAddress = vm.envAddress("FACTORY_ADDRESS");
        address wethAddress = vm.envAddress("WETH_ADDRESS");
        
        console.log("Deploying Router with:");
        console.log("Factory:", factoryAddress);
        console.log("WETH:", wethAddress);
        
        // 开始广播交易
        vm.startBroadcast(deployerPrivateKey);
        
        // 部署 Router 合约
        UniswapV2Router02 router = new UniswapV2Router02(factoryAddress, wethAddress);
        
        console.log("Router deployed at:", address(router));
        
        vm.stopBroadcast();
        
        // 输出部署信息
        console.log("\n=== Deployment Summary ===");
        console.log("Router Address:", address(router));
        console.log("Factory Address:", factoryAddress);
        console.log("WETH Address:", wethAddress);
    }
}

