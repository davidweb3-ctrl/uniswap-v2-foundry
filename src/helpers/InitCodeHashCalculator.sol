// SPDX-License-Identifier: MIT
pragma solidity =0.5.16;

import '../UniswapV2Pair.sol';

/**
 * @title InitCodeHashCalculator
 * @notice 辅助合约，用于计算 UniswapV2Pair 的 init_code_hash
 * @dev 这个合约使用 0.5.16 版本，可以访问 UniswapV2Pair 的 creationCode
 * 
 * 使用方法：
 * 1. 部署此合约
 * 2. 调用 getInitCodeHash() 获取哈希值
 */
contract InitCodeHashCalculator {
    /**
     * @notice 计算 UniswapV2Pair 合约的 init_code_hash
     * @return initCodeHash 创建字节码的 keccak256 哈希值
     */
    function getInitCodeHash() external pure returns (bytes32) {
        bytes memory bytecode = type(UniswapV2Pair).creationCode;
        return keccak256(bytecode);
    }
    
    /**
     * @notice 获取创建字节码的长度
     * @return length 字节码长度
     */
    function getCreationCodeLength() external pure returns (uint256) {
        bytes memory bytecode = type(UniswapV2Pair).creationCode;
        return bytecode.length;
    }
}

