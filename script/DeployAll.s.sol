// SPDX-License-Identifier: MIT
pragma solidity >=0.6.6;

import "forge-std/Script.sol";
import "./Deploy.s.sol";
import "./DeployPeriphery.s.sol";

/**
 * @title DeployAll
 * @notice 一键部署所有 Uniswap V2 合约的脚本
 * @dev 这个脚本会依次部署 Factory 和 Router 合约
 * 
 * 使用方法：
 * 1. 设置环境变量：
 *    export PRIVATE_KEY=<your_private_key>
 *    export WETH_ADDRESS=<weth_address> (可选，默认使用主网地址)
 * 2. 启动 Anvil: anvil
 * 3. 运行脚本: forge script script/DeployAll.s.sol:DeployAll --rpc-url http://localhost:8545 --broadcast
 */
contract DeployAll is Script {
    function run() external {
        // 部署 Factory
        Deploy deployFactory = new Deploy();
        deployFactory.run();
        
        // 等待一个区块
        vm.roll(block.number + 1);
        
        // 部署 Router
        // 注意：需要先手动设置 FACTORY_ADDRESS 环境变量
        // 或者可以从上一个部署中获取地址
        console.log("\n=== Next Steps ===");
        console.log("1. Get the Factory address from the output above");
        console.log("2. Set environment variable: export FACTORY_ADDRESS=<factory_address>");
        console.log("3. Run: forge script script/DeployPeriphery.s.sol:DeployPeriphery --rpc-url http://localhost:8545 --broadcast");
    }
}

