// SPDX-License-Identifier: MIT
pragma solidity >=0.6.2 <0.9.0;

import "forge-std/Script.sol";
import "../src/helpers/InitCodeHashCalculator.sol";

/**
 * @title CalculateInitCodeHash
 * @notice 计算 UniswapV2Pair 合约的 init_code_hash
 * @dev 这个脚本用于计算正确的 init_code_hash，需要在部署后更新到 UniswapV2Library.sol
 * 
 * init_code_hash 说明：
 * - init_code_hash 是 UniswapV2Pair 合约创建字节码的 keccak256 哈希值
 * - 它用于在 UniswapV2Library.pairFor 函数中计算交易对的 CREATE2 地址
 * - 如果 Pair 合约的字节码发生变化，init_code_hash 也会变化
 * - 必须确保 Library 中的 init_code_hash 与实际部署的 Pair 合约匹配
 * 
 * 使用方法：
 * forge script script/CalculateInitCodeHash.s.sol:CalculateInitCodeHash --via-ir
 * 
 * 注意：必须使用 --via-ir 标志以支持多个 Solidity 版本
 */
contract CalculateInitCodeHash is Script {
    function run() external {
        // 部署辅助合约来计算 init_code_hash
        // 注意：InitCodeHashCalculator 使用 0.5.16，所以需要通过 --via-ir 编译
        InitCodeHashCalculator calculator = new InitCodeHashCalculator();
        bytes32 initCodeHash = calculator.getInitCodeHash();
        uint256 codeLength = calculator.getCreationCodeLength();
        
        console.log("=== Init Code Hash Calculation ===");
        console.log("Pair Contract Creation Code Length:", codeLength);
        console.log("\nInit Code Hash (bytes32):");
        console.logBytes32(initCodeHash);
        console.log("\nInit Code Hash (hex string):");
        console.log(vm.toString(initCodeHash));
        
        // 输出用于更新 Library 的格式
        console.log("\n=== Update UniswapV2Library.sol ===");
        console.log("Replace the init_code_hash in pairFor function:");
        console.log("OLD: hex'96e8ac4277198ff8b6f785478aa9a39f403cb768dd02cbee326c3e7da348845f'");
        console.log("NEW: hex'", vm.toString(initCodeHash), "'");
        
        // 验证当前 Library 中的值
        bytes32 currentHash = 0x96e8ac4277198ff8b6f785478aa9a39f403cb768dd02cbee326c3e7da348845f;
        if (initCodeHash == currentHash) {
            console.log("\n✓ Current hash in library is CORRECT");
        } else {
            console.log("\n✗ Current hash in library is INCORRECT - needs update!");
            console.log("  Current:", vm.toString(currentHash));
            console.log("  Calculated:", vm.toString(initCodeHash));
        }
    }
}

