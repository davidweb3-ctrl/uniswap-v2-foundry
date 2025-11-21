// SPDX-License-Identifier: MIT
pragma solidity >=0.6.6;

import "forge-std/Script.sol";

/**
 * @title DeployWETH
 * @notice 部署 WETH 合约的脚本（如果需要）
 * @dev 在 Anvil 上，可以使用预部署的 WETH 地址，或者部署一个新的
 * 
 * 注意：Anvil 通常已经预部署了 WETH，地址是 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2
 * 如果使用预部署的，可以直接使用该地址，无需运行此脚本
 */
contract DeployWETH is Script {
    // 简化的 WETH 合约（仅用于测试）
    // 在实际部署中，应该使用标准的 WETH9 合约
    address constant WETH9_ADDRESS = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    
    function run() external {
        console.log("WETH9 Address (Mainnet):", WETH9_ADDRESS);
        console.log("\nFor Anvil local testing:");
        console.log("Option 1: Use the pre-deployed WETH at:", WETH9_ADDRESS);
        console.log("Option 2: Deploy a new WETH contract");
        console.log("\nTo deploy a new WETH, you can use the WETH9 contract from:");
        console.log("https://github.com/Uniswap/v2-periphery/blob/master/contracts/test/WETH9.sol");
    }
}

