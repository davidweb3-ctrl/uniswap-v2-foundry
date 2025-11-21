pragma solidity =0.5.16;

import './interfaces/IUniswapV2Factory.sol';
import './UniswapV2Pair.sol';

/**
 * @title UniswapV2Factory
 * @notice 工厂合约，负责创建和管理 Uniswap V2 交易对（Pair）
 * @dev 这是 Uniswap V2 的核心合约之一，使用 CREATE2 确定性地址创建交易对
 * 
 * 核心功能：
 * 1. 创建新的交易对（token0/token1）
 * 2. 管理所有已创建的交易对
 * 3. 设置协议费用接收地址
 * 
 * 安全特性：
 * - 使用 CREATE2 确保交易对地址的确定性
 * - 防止重复创建相同的交易对
 * - 只有 feeToSetter 可以修改费用设置
 */
contract UniswapV2Factory is IUniswapV2Factory {
    // 协议费用接收地址（如果启用，将接收交易手续费的 1/6）
    address public feeTo;
    
    // 有权设置 feeTo 地址的账户
    address public feeToSetter;

    // 映射：token0 => token1 => pair 地址
    // 用于快速查找两个代币之间的交易对地址
    mapping(address => mapping(address => address)) public getPair;
    
    // 存储所有已创建的交易对地址数组
    address[] public allPairs;

    // 事件：当新的交易对被创建时触发
    event PairCreated(address indexed token0, address indexed token1, address pair, uint);

    /**
     * @notice 构造函数，初始化工厂合约
     * @param _feeToSetter 初始的 feeToSetter 地址，拥有设置费用接收地址的权限
     * @dev 部署时设置 feeToSetter，后续可以通过 setFeeToSetter 修改
     */
    constructor(address _feeToSetter) public {
        feeToSetter = _feeToSetter;
    }

    /**
     * @notice 返回已创建的交易对总数
     * @return 交易对数组的长度
     */
    function allPairsLength() external view returns (uint) {
        return allPairs.length;
    }

    /**
     * @notice 创建新的交易对
     * @param tokenA 第一个代币地址
     * @param tokenB 第二个代币地址
     * @return pair 新创建的交易对合约地址
     * 
     * @dev 详细步骤：
     * 1. 验证两个代币地址不相同
     * 2. 对代币地址进行排序（确保 token0 < token1，保证一致性）
     * 3. 验证代币地址不为零地址
     * 4. 检查该交易对是否已存在
     * 5. 使用 CREATE2 确定性部署创建 Pair 合约
     * 6. 初始化 Pair 合约（设置 token0 和 token1）
     * 7. 更新映射和数组
     * 8. 触发 PairCreated 事件
     * 
     * CREATE2 说明：
     * - 使用 keccak256(abi.encodePacked(token0, token1)) 作为 salt
     * - 确保相同参数下总是创建相同地址的交易对
     * - 即使在不同链上，只要 Factory 地址和 Pair 字节码相同，地址就相同
     */
    function createPair(address tokenA, address tokenB) external returns (address pair) {
        // 步骤 1: 验证两个代币地址不相同
        require(tokenA != tokenB, 'UniswapV2: IDENTICAL_ADDRESSES');
        
        // 步骤 2: 对代币地址进行排序
        // 确保 token0 < token1，这样无论传入顺序如何，都能得到一致的排序
        // 这是为了保持数据一致性和简化查找逻辑
        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        
        // 步骤 3: 验证排序后的 token0 不为零地址
        require(token0 != address(0), 'UniswapV2: ZERO_ADDRESS');
        
        // 步骤 4: 检查该交易对是否已存在
        // 如果 getPair[token0][token1] 不为零地址，说明交易对已存在
        require(getPair[token0][token1] == address(0), 'UniswapV2: PAIR_EXISTS'); // single check is sufficient
        
        // 步骤 5: 准备 CREATE2 部署所需的字节码
        // type(UniswapV2Pair).creationCode 获取 Pair 合约的创建字节码
        bytes memory bytecode = type(UniswapV2Pair).creationCode;
        
        // 步骤 6: 计算 CREATE2 的 salt
        // 使用 token0 和 token1 的编码作为 salt，确保确定性地址
        bytes32 salt = keccak256(abi.encodePacked(token0, token1));
        
        // 步骤 7: 使用内联汇编执行 CREATE2 操作
        // CREATE2 格式: keccak256(0xff ++ deployer_address ++ salt ++ keccak256(init_code))[12:]
        // 这里 deployer_address 是 Factory 合约地址，salt 是上面计算的
        assembly {
            // create2(v, p, n, s) 参数：
            // v: 发送的 ETH 数量（这里是 0）
            // p: 字节码在内存中的起始位置（add(bytecode, 32) 跳过长度字段）
            // n: 字节码长度（mload(bytecode) 读取长度）
            // s: salt 值
            pair := create2(0, add(bytecode, 32), mload(bytecode), salt)
        }
        
        // 步骤 8: 初始化新创建的 Pair 合约
        // 设置 token0 和 token1，只能由 Factory 调用
        IUniswapV2Pair(pair).initialize(token0, token1);
        
        // 步骤 9: 更新映射，记录新创建的交易对
        // 同时更新两个方向，方便双向查询
        getPair[token0][token1] = pair;
        getPair[token1][token0] = pair; // populate mapping in the reverse direction
        
        // 步骤 10: 将新交易对地址添加到数组
        allPairs.push(pair);
        
        // 步骤 11: 触发事件，通知外部系统新交易对已创建
        emit PairCreated(token0, token1, pair, allPairs.length);
    }

    /**
     * @notice 设置协议费用接收地址
     * @param _feeTo 新的费用接收地址
     * @dev 只有 feeToSetter 可以调用
     * 
     * 费用机制说明：
     * - 如果 feeTo 设置为非零地址，协议将收取交易手续费的 1/6
     * - 费用通过铸造 LP token 的方式收取，而不是直接扣除
     * - 如果设置为零地址，则不收取协议费用
     */
    function setFeeTo(address _feeTo) external {
        require(msg.sender == feeToSetter, 'UniswapV2: FORBIDDEN');
        feeTo = _feeTo;
    }

    /**
     * @notice 设置新的 feeToSetter 地址
     * @param _feeToSetter 新的 feeToSetter 地址
     * @dev 只有当前的 feeToSetter 可以调用
     * 
     * 权限转移：
     * - 这是一个权限转移操作，调用后新的地址将拥有设置 feeTo 的权限
     * - 可以设置为零地址来永久禁用费用功能
     */
    function setFeeToSetter(address _feeToSetter) external {
        require(msg.sender == feeToSetter, 'UniswapV2: FORBIDDEN');
        feeToSetter = _feeToSetter;
    }
}

