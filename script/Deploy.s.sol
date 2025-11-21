// SPDX-License-Identifier: MIT
pragma solidity >=0.6.2 <0.9.0;

import "forge-std/Script.sol";
import "../src/helpers/InitCodeHashCalculator.sol";

/**
 * @title Deploy
 * @notice 部署 Uniswap V2 Factory 合约的脚本
 * @dev 这个脚本用于在 Anvil 本地测试网络上部署 Factory 合约
 * 
 * 重要说明：
 * 由于版本兼容性问题（Factory 使用 0.5.16，脚本使用 0.6.2+），
 * 本脚本只计算 init_code_hash。Factory 合约需要使用以下方式之一部署：
 * 
 * 方法 1（推荐）：使用 forge create
 *   forge create src/UniswapV2Factory.sol:UniswapV2Factory \
 *     --constructor-args <feeToSetter> \
 *     --rpc-url http://localhost:8545 \
 *     --private-key <your_private_key>
 * 
 * 方法 2：使用 --via-ir 编译（可能仍有警告，但不影响功能）
 *   forge script script/DeployFactoryViaIR.s.sol:DeployFactoryViaIR \
 *     --via-ir --rpc-url http://localhost:8545 --broadcast
 * 
 * 使用方法：
 * 1. 启动 Anvil: anvil
 * 2. 设置环境变量: export PRIVATE_KEY=<your_private_key>
 * 3. 运行脚本计算 init_code_hash: forge script script/Deploy.s.sol:Deploy --via-ir
 * 4. 使用 forge create 部署 Factory（见上方方法 1）
 */
contract Deploy is Script {
    function run() external {
        console.log("=== Uniswap V2 Factory Deployment Helper ===");
        console.log("\nThis script calculates the init_code_hash for UniswapV2Pair.");
        console.log("To deploy Factory, use one of the following methods:\n");
        
        console.log("Method 1 (Recommended): Use forge create");
        console.log("  forge create src/UniswapV2Factory.sol:UniswapV2Factory \\");
        console.log("    --constructor-args <feeToSetter> \\");
        console.log("    --rpc-url http://localhost:8545 \\");
        console.log("    --private-key <your_private_key>\n");
        
        // 计算 init_code_hash
        console.log("Calculating init_code_hash...");
        InitCodeHashCalculator calculator = new InitCodeHashCalculator();
        bytes32 initCodeHash = calculator.getInitCodeHash();
        uint256 codeLength = calculator.getCreationCodeLength();
        
        console.log("\n=== Init Code Hash Calculation ===");
        console.log("Creation Code Length:", codeLength);
        console.log("Init Code Hash:");
        console.logBytes32(initCodeHash);
        console.log("Init Code Hash (hex):");
        console.log(vm.toString(initCodeHash));
        
        // 输出部署信息
        console.log("\n=== Next Steps ===");
        console.log("1. Deploy Factory using forge create (see Method 1 above)");
        console.log("2. Update init_code_hash in UniswapV2Library.sol:");
        console.log("   OLD: hex'96e8ac4277198ff8b6f785478aa9a39f403cb768dd02cbee326c3e7da348845f'");
        console.log("   NEW: hex'", vm.toString(initCodeHash), "'");
        console.log("3. Deploy Router after updating init_code_hash");
    }
}

