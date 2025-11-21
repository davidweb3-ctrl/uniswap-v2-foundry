pragma solidity =0.5.16;

import './interfaces/IUniswapV2Pair.sol';
import './UniswapV2ERC20.sol';
import './libraries/Math.sol';
import './libraries/UQ112x112.sol';
import './interfaces/IERC20.sol';
import './interfaces/IUniswapV2Factory.sol';
import './interfaces/IUniswapV2Callee.sol';

/**
 * @title UniswapV2Pair
 * @notice Uniswap V2 的核心交易对合约，实现自动做市商（AMM）功能
 * @dev 这是 Uniswap V2 最核心的合约，实现了恒定乘积公式 x * y = k
 * 
 * 核心功能：
 * 1. 流动性管理：mint（添加流动性）和 burn（移除流动性）
 * 2. 代币交换：swap（执行代币交换）
 * 3. 价格预言机：累积价格（price0CumulativeLast, price1CumulativeLast）
 * 4. 协议费用：可选的协议费用机制（1/6 的交易手续费）
 * 
 * 数学原理：
 * - 恒定乘积公式：reserve0 * reserve1 = k（常数）
 * - 交换时保持 k 不变（扣除手续费后）
 * - 手续费：0.3%（1000 中的 3）
 * - 协议费用：如果启用，收取增长部分的 1/6
 */
contract UniswapV2Pair is IUniswapV2Pair, UniswapV2ERC20 {
    using SafeMath  for uint;
    using UQ112x112 for uint224;

    // 最小流动性：首次添加流动性时永久锁定的 LP token 数量
    // 防止首次添加流动性时被全部提取，导致除零错误
    uint public constant MINIMUM_LIQUIDITY = 10**3;
    
    // ERC20 transfer 函数的选择器
    // 用于低级别调用代币合约的 transfer 函数
    bytes4 private constant SELECTOR = bytes4(keccak256(bytes('transfer(address,uint256)')));

    // 工厂合约地址（创建此 Pair 的 Factory）
    address public factory;
    
    // 交易对中的两个代币地址（已排序，token0 < token1）
    address public token0;
    address public token1;

    // 储备量：使用 uint112 以节省 gas（单个存储槽）
    // 三个变量打包在一个存储槽中（112 + 112 + 32 = 256 bits）
    uint112 private reserve0;           // token0 的储备量
    uint112 private reserve1;           // token1 的储备量
    uint32  private blockTimestampLast; // 上次更新储备量的区块时间戳

    // 价格累积值：用于价格预言机
    // 这些值在每个区块首次交换时更新，用于计算时间加权平均价格（TWAP）
    uint public price0CumulativeLast; // token0 相对于 token1 的累积价格
    uint public price1CumulativeLast; // token1 相对于 token0 的累积价格
    
    // 上次流动性事件后的 k 值（reserve0 * reserve1）
    // 用于计算协议费用
    uint public kLast;

    // 重入锁：防止重入攻击
    uint private unlocked = 1;
    modifier lock() {
        require(unlocked == 1, 'UniswapV2: LOCKED');
        unlocked = 0;
        _;
        unlocked = 1;
    }

    /**
     * @notice 获取当前储备量和时间戳
     * @return _reserve0 token0 的储备量
     * @return _reserve1 token1 的储备量
     * @return _blockTimestampLast 上次更新的区块时间戳
     */
    function getReserves() public view returns (uint112 _reserve0, uint112 _reserve1, uint32 _blockTimestampLast) {
        _reserve0 = reserve0;
        _reserve1 = reserve1;
        _blockTimestampLast = blockTimestampLast;
    }

    /**
     * @notice 安全地转移代币
     * @param token 代币合约地址
     * @param to 接收地址
     * @param value 转移数量
     * @dev 使用低级别调用，兼容不返回 bool 的代币（如 USDT）
     */
    function _safeTransfer(address token, address to, uint value) private {
        // 步骤 1: 使用 call 调用代币的 transfer 函数
        // abi.encodeWithSelector 编码函数调用
        (bool success, bytes memory data) = token.call(abi.encodeWithSelector(SELECTOR, to, value));
        
        // 步骤 2: 验证调用成功
        // 有些代币返回 bool，有些不返回（返回空）
        require(success && (data.length == 0 || abi.decode(data, (bool))), 'UniswapV2: TRANSFER_FAILED');
    }

    event Mint(address indexed sender, uint amount0, uint amount1);
    event Burn(address indexed sender, uint amount0, uint amount1, address indexed to);
    event Swap(
        address indexed sender,
        uint amount0In,
        uint amount1In,
        uint amount0Out,
        uint amount1Out,
        address indexed to
    );
    event Sync(uint112 reserve0, uint112 reserve1);

    /**
     * @notice 构造函数
     * @dev 设置 factory 为部署者（应该是 Factory 合约）
     */
    constructor() public {
        factory = msg.sender;
    }

    /**
     * @notice 初始化交易对
     * @param _token0 第一个代币地址（已排序）
     * @param _token1 第二个代币地址（已排序）
     * @dev 只能由 Factory 合约调用一次
     */
    function initialize(address _token0, address _token1) external {
        require(msg.sender == factory, 'UniswapV2: FORBIDDEN'); // sufficient check
        token0 = _token0;
        token1 = _token1;
    }

    /**
     * @notice 更新储备量和价格累积值
     * @param balance0 token0 的当前余额
     * @param balance1 token1 的当前余额
     * @param _reserve0 token0 的旧储备量
     * @param _reserve1 token1 的旧储备量
     * @dev 这是核心的内部函数，每次交换或流动性操作后都会调用
     * 
     * 价格累积计算：
     * - 使用 UQ112x112 定点数格式存储价格（112 位整数，112 位小数）
     * - 价格 = reserve1 / reserve0（token0 相对于 token1 的价格）
     * - 累积价格 = 价格 * 时间差
     * - 用于计算时间加权平均价格（TWAP）
     */
    function _update(uint balance0, uint balance1, uint112 _reserve0, uint112 _reserve1) private {
        // 步骤 1: 验证余额不超过 uint112 最大值
        require(balance0 <= uint112(-1) && balance1 <= uint112(-1), 'UniswapV2: OVERFLOW');
        
        // 步骤 2: 获取当前区块时间戳（取模 2^32 防止溢出）
        uint32 blockTimestamp = uint32(block.timestamp % 2**32);
        
        // 步骤 3: 计算时间差（允许溢出，因为是无符号减法）
        uint32 timeElapsed = blockTimestamp - blockTimestampLast; // overflow is desired
        
        // 步骤 4: 如果时间已过且储备量不为零，更新价格累积值
        if (timeElapsed > 0 && _reserve0 != 0 && _reserve1 != 0) {
            // 步骤 4.1: 计算 token0 的价格累积
            // 价格 = reserve1 / reserve0
            // 使用 UQ112x112 编码确保精度
            // * never overflows, and + overflow is desired
            price0CumulativeLast += uint(UQ112x112.encode(_reserve1).uqdiv(_reserve0)) * timeElapsed;
            
            // 步骤 4.2: 计算 token1 的价格累积
            // 价格 = reserve0 / reserve1
            price1CumulativeLast += uint(UQ112x112.encode(_reserve0).uqdiv(_reserve1)) * timeElapsed;
        }
        
        // 步骤 5: 更新储备量和时间戳
        reserve0 = uint112(balance0);
        reserve1 = uint112(balance1);
        blockTimestampLast = blockTimestamp;
        
        // 步骤 6: 触发同步事件
        emit Sync(reserve0, reserve1);
    }

    /**
     * @notice 铸造协议费用（如果启用）
     * @param _reserve0 token0 的储备量
     * @param _reserve1 token1 的储备量
     * @return feeOn 是否启用了协议费用
     * @dev 协议费用机制：
     * - 如果 feeTo 地址被设置，协议收取交易手续费的 1/6
     * - 费用通过铸造 LP token 的方式收取，而不是直接扣除代币
     * - 费用 = (sqrt(k) - sqrt(kLast)) * totalSupply / (5 * sqrt(k) + sqrt(kLast))
     * - 这确保了费用与流动性增长成比例
     */
    function _mintFee(uint112 _reserve0, uint112 _reserve1) private returns (bool feeOn) {
        // 步骤 1: 检查是否启用了协议费用
        address feeTo = IUniswapV2Factory(factory).feeTo();
        feeOn = feeTo != address(0);
        
        // 步骤 2: 获取上次的 k 值
        uint _kLast = kLast; // gas savings
        
        // 步骤 3: 如果启用了费用且 kLast 不为零
        if (feeOn) {
            if (_kLast != 0) {
                // 步骤 3.1: 计算当前的 k 值（reserve0 * reserve1）
                uint rootK = Math.sqrt(uint(_reserve0).mul(_reserve1));
                
                // 步骤 3.2: 计算上次的 k 值
                uint rootKLast = Math.sqrt(_kLast);
                
                // 步骤 3.3: 如果 k 值增加了（流动性增长）
                if (rootK > rootKLast) {
                    // 步骤 3.4: 计算应铸造的 LP token 数量
                    // 公式：numerator = totalSupply * (rootK - rootKLast)
                    uint numerator = totalSupply.mul(rootK.sub(rootKLast));
                    
                    // 步骤 3.5: 计算分母
                    // 公式：denominator = rootK * 5 + rootKLast
                    // 这相当于收取增长部分的 1/6（因为 1/(5+1) = 1/6）
                    uint denominator = rootK.mul(5).add(rootKLast);
                    
                    // 步骤 3.6: 计算应铸造的流动性
                    uint liquidity = numerator / denominator;
                    
                    // 步骤 3.7: 如果流动性大于零，铸造给 feeTo 地址
                    if (liquidity > 0) _mint(feeTo, liquidity);
                }
            }
        } else if (_kLast != 0) {
            // 步骤 4: 如果费用被禁用，重置 kLast
            kLast = 0;
        }
    }

    /**
     * @notice 添加流动性，铸造 LP token
     * @param to LP token 的接收地址
     * @return liquidity 铸造的 LP token 数量
     * @dev 这是添加流动性的核心函数
     * 
     * 流动性计算公式：
     * - 首次添加：liquidity = sqrt(amount0 * amount1) - MINIMUM_LIQUIDITY
     * - 后续添加：liquidity = min(amount0 * totalSupply / reserve0, amount1 * totalSupply / reserve1)
     * 
     * 详细步骤：
     * 1. 获取当前储备量
     * 2. 获取合约中的代币余额
     * 3. 计算新增的代币数量
     * 4. 处理协议费用
     * 5. 计算应铸造的 LP token 数量
     * 6. 如果是首次添加，锁定最小流动性
     * 7. 铸造 LP token
     * 8. 更新储备量
     */
    function mint(address to) external lock returns (uint liquidity) {
        // 步骤 1: 获取当前储备量（gas 优化：缓存读取）
        (uint112 _reserve0, uint112 _reserve1,) = getReserves(); // gas savings
        
        // 步骤 2: 获取合约中两个代币的实际余额
        uint balance0 = IERC20(token0).balanceOf(address(this));
        uint balance1 = IERC20(token1).balanceOf(address(this));
        
        // 步骤 3: 计算新增的代币数量（当前余额 - 旧储备量）
        uint amount0 = balance0.sub(_reserve0);
        uint amount1 = balance1.sub(_reserve1);

        // 步骤 4: 处理协议费用（如果启用）
        bool feeOn = _mintFee(_reserve0, _reserve1);
        
        // 步骤 5: 获取总供应量（必须在 _mintFee 之后，因为可能更新了 totalSupply）
        uint _totalSupply = totalSupply; // gas savings, must be defined here since totalSupply can update in _mintFee
        
        // 步骤 6: 计算应铸造的 LP token 数量
        if (_totalSupply == 0) {
            // 步骤 6.1: 首次添加流动性
            // 公式：liquidity = sqrt(amount0 * amount1) - MINIMUM_LIQUIDITY
            // 使用几何平均数确保 LP token 的价值与代币比例无关
            liquidity = Math.sqrt(amount0.mul(amount1)).sub(MINIMUM_LIQUIDITY);
            
            // 步骤 6.2: 永久锁定最小流动性，防止首次添加时被全部提取
            // 这确保了总供应量永远不为零，避免除零错误
            _mint(address(0), MINIMUM_LIQUIDITY); // permanently lock the first MINIMUM_LIQUIDITY tokens
        } else {
            // 步骤 6.3: 后续添加流动性
            // 根据两个代币的比例，取较小值，确保按比例添加
            // 公式：liquidity = min(amount0 * totalSupply / reserve0, amount1 * totalSupply / reserve1)
            liquidity = Math.min(amount0.mul(_totalSupply) / _reserve0, amount1.mul(_totalSupply) / _reserve1);
        }
        
        // 步骤 7: 验证流动性大于零
        require(liquidity > 0, 'UniswapV2: INSUFFICIENT_LIQUIDITY_MINTED');
        
        // 步骤 8: 铸造 LP token 给接收者
        _mint(to, liquidity);

        // 步骤 9: 更新储备量（使用实际余额）
        _update(balance0, balance1, _reserve0, _reserve1);
        
        // 步骤 10: 如果启用了费用，更新 kLast
        if (feeOn) kLast = uint(reserve0).mul(reserve1); // reserve0 and reserve1 are up-to-date
        
        // 步骤 11: 触发 Mint 事件
        emit Mint(msg.sender, amount0, amount1);
    }

    /**
     * @notice 移除流动性，销毁 LP token
     * @param to 代币的接收地址
     * @return amount0 返回的 token0 数量
     * @return amount1 返回的 token1 数量
     * @dev 这是移除流动性的核心函数
     * 
     * 详细步骤：
     * 1. 获取当前储备量
     * 2. 获取合约中的 LP token 余额（应该等于要销毁的数量）
     * 3. 处理协议费用
     * 4. 计算应返回的代币数量（按比例）
     * 5. 销毁 LP token
     * 6. 转移代币给接收者
     * 7. 更新储备量
     */
    function burn(address to) external lock returns (uint amount0, uint amount1) {
        // 步骤 1: 获取当前储备量（gas 优化）
        (uint112 _reserve0, uint112 _reserve1,) = getReserves(); // gas savings
        
        // 步骤 2: 缓存代币地址（gas 优化）
        address _token0 = token0;                                // gas savings
        address _token1 = token1;                                // gas savings
        
        // 步骤 3: 获取合约中两个代币的实际余额
        uint balance0 = IERC20(_token0).balanceOf(address(this));
        uint balance1 = IERC20(_token1).balanceOf(address(this));
        
        // 步骤 4: 获取要销毁的 LP token 数量（应该是合约持有的数量）
        uint liquidity = balanceOf[address(this)];

        // 步骤 5: 处理协议费用
        bool feeOn = _mintFee(_reserve0, _reserve1);
        
        // 步骤 6: 获取总供应量（必须在 _mintFee 之后）
        uint _totalSupply = totalSupply; // gas savings, must be defined here since totalSupply can update in _mintFee
        
        // 步骤 7: 计算应返回的代币数量（按比例）
        // 使用实际余额而不是储备量，确保按比例分配
        amount0 = liquidity.mul(balance0) / _totalSupply; // using balances ensures pro-rata distribution
        amount1 = liquidity.mul(balance1) / _totalSupply; // using balances ensures pro-rata distribution
        
        // 步骤 8: 验证返回数量大于零
        require(amount0 > 0 && amount1 > 0, 'UniswapV2: INSUFFICIENT_LIQUIDITY_BURNED');
        
        // 步骤 9: 销毁 LP token
        _burn(address(this), liquidity);
        
        // 步骤 10: 转移代币给接收者
        _safeTransfer(_token0, to, amount0);
        _safeTransfer(_token1, to, amount1);
        
        // 步骤 11: 重新获取余额（转移后）
        balance0 = IERC20(_token0).balanceOf(address(this));
        balance1 = IERC20(_token1).balanceOf(address(this));

        // 步骤 12: 更新储备量
        _update(balance0, balance1, _reserve0, _reserve1);
        
        // 步骤 13: 如果启用了费用，更新 kLast
        if (feeOn) kLast = uint(reserve0).mul(reserve1); // reserve0 and reserve1 are up-to-date
        
        // 步骤 14: 触发 Burn 事件
        emit Burn(msg.sender, amount0, amount1, to);
    }

    /**
     * @notice 执行代币交换
     * @param amount0Out 输出的 token0 数量（如果为 0 则不输出）
     * @param amount1Out 输出的 token1 数量（如果为 0 则不输出）
     * @param to 接收输出代币的地址
     * @param data 回调数据（用于闪电贷）
     * @dev 这是执行交换的核心函数
     * 
     * 交换机制：
     * - 恒定乘积公式：reserve0 * reserve1 = k
     * - 交换后：(reserve0 + amount0In - amount0Out) * (reserve1 + amount1In - amount1Out) >= k
     * - 手续费：0.3%（1000 中的 3）
     * - 验证：balance0Adjusted * balance1Adjusted >= reserve0 * reserve1 * 1000^2
     * 
     * 详细步骤：
     * 1. 验证输出数量大于零
     * 2. 验证输出数量不超过储备量
     * 3. 先转移输出代币（乐观转移）
     * 4. 如果提供了回调数据，执行回调（闪电贷）
     * 5. 获取新的余额
     * 6. 计算输入数量
     * 7. 验证输入数量大于零
     * 8. 验证恒定乘积（扣除手续费后）
     * 9. 更新储备量
     */
    function swap(uint amount0Out, uint amount1Out, address to, bytes calldata data) external lock {
        // 步骤 1: 验证至少有一个输出数量大于零
        require(amount0Out > 0 || amount1Out > 0, 'UniswapV2: INSUFFICIENT_OUTPUT_AMOUNT');
        
        // 步骤 2: 获取当前储备量
        (uint112 _reserve0, uint112 _reserve1,) = getReserves(); // gas savings
        
        // 步骤 3: 验证输出数量不超过储备量
        require(amount0Out < _reserve0 && amount1Out < _reserve1, 'UniswapV2: INSUFFICIENT_LIQUIDITY');

        uint balance0;
        uint balance1;
        
        { // scope for _token{0,1}, avoids stack too deep errors
        // 步骤 4: 缓存代币地址
        address _token0 = token0;
        address _token1 = token1;
        
        // 步骤 5: 验证接收地址不是代币地址（防止错误）
        require(to != _token0 && to != _token1, 'UniswapV2: INVALID_TO');
        
        // 步骤 6: 乐观转移输出代币
        // 先转移，后验证，这是 Uniswap 的设计模式
        if (amount0Out > 0) _safeTransfer(_token0, to, amount0Out); // optimistically transfer tokens
        if (amount1Out > 0) _safeTransfer(_token1, to, amount1Out); // optimistically transfer tokens
        
        // 步骤 7: 如果提供了回调数据，执行回调（用于闪电贷）
        // 这允许接收者在收到代币后执行任意操作
        if (data.length > 0) IUniswapV2Callee(to).uniswapV2Call(msg.sender, amount0Out, amount1Out, data);
        
        // 步骤 8: 获取转移后的实际余额
        balance0 = IERC20(_token0).balanceOf(address(this));
        balance1 = IERC20(_token1).balanceOf(address(this));
        }
        
        // 步骤 9: 计算输入数量
        // 输入数量 = 新余额 - (旧储备量 - 输出数量)
        // 如果新余额小于预期，说明输入不足
        uint amount0In = balance0 > _reserve0 - amount0Out ? balance0 - (_reserve0 - amount0Out) : 0;
        uint amount1In = balance1 > _reserve1 - amount1Out ? balance1 - (_reserve1 - amount1Out) : 0;
        
        // 步骤 10: 验证至少有一个输入数量大于零
        require(amount0In > 0 || amount1In > 0, 'UniswapV2: INSUFFICIENT_INPUT_AMOUNT');
        
        { // scope for reserve{0,1}Adjusted, avoids stack too deep errors
        // 步骤 11: 计算调整后的余额（扣除手续费）
        // 手续费：0.3% = 3/1000
        // 调整后余额 = 余额 * 1000 - 输入 * 3
        uint balance0Adjusted = balance0.mul(1000).sub(amount0In.mul(3));
        uint balance1Adjusted = balance1.mul(1000).sub(amount1In.mul(3));
        
        // 步骤 12: 验证恒定乘积公式（扣除手续费后）
        // 要求：balance0Adjusted * balance1Adjusted >= reserve0 * reserve1 * 1000^2
        // 这确保了 k 值在扣除手续费后不会减少
        require(balance0Adjusted.mul(balance1Adjusted) >= uint(_reserve0).mul(_reserve1).mul(1000**2), 'UniswapV2: K');
        }

        // 步骤 13: 更新储备量
        _update(balance0, balance1, _reserve0, _reserve1);
        
        // 步骤 14: 触发 Swap 事件
        emit Swap(msg.sender, amount0In, amount1In, amount0Out, amount1Out, to);
    }

    /**
     * @notice 强制余额与储备量匹配（移除多余的代币）
     * @param to 接收多余代币的地址
     * @dev 用于处理不标准的代币转账（如税费代币）
     * 
     * 使用场景：
     * - 如果代币合约在转账时收取费用，实际余额会小于储备量
     * - 调用此函数可以提取多余的代币（如果有）
     */
    function skim(address to) external lock {
        address _token0 = token0; // gas savings
        address _token1 = token1; // gas savings
        // 转移余额与储备量之间的差额
        _safeTransfer(_token0, to, IERC20(_token0).balanceOf(address(this)).sub(reserve0));
        _safeTransfer(_token1, to, IERC20(_token1).balanceOf(address(this)).sub(reserve1));
    }

    /**
     * @notice 强制储备量与余额匹配（同步储备量）
     * @dev 用于处理不标准的代币转账
     * 
     * 使用场景：
     * - 如果代币合约在转账时收取费用，储备量可能不准确
     * - 调用此函数可以更新储备量以匹配实际余额
     */
    function sync() external lock {
        _update(IERC20(token0).balanceOf(address(this)), IERC20(token1).balanceOf(address(this)), reserve0, reserve1);
    }
}

