pragma solidity =0.6.6;

import './interfaces/IUniswapV2Factory.sol';
import './libraries/TransferHelper.sol';
import './interfaces/IUniswapV2Router02.sol';
import './libraries/UniswapV2Library.sol';
import './libraries/SafeMathRouter.sol';
import './interfaces/IERC20.sol';
import './interfaces/IWETH.sol';

/**
 * @title UniswapV2Router02
 * @notice Uniswap V2 的路由器合约，提供用户友好的接口来与 Uniswap V2 交互
 * @dev 这是用户与 Uniswap V2 交互的主要入口点
 * 
 * 核心功能：
 * 1. 添加流动性：支持 ERC20/ERC20 和 ERC20/ETH 交易对
 * 2. 移除流动性：支持移除流动性并提取代币
 * 3. 代币交换：支持多种交换模式（精确输入、精确输出等）
 * 4. 支持税费代币：支持在转账时收取费用的代币
 * 5. Permit 功能：支持使用签名进行授权，无需先发送交易
 * 
 * 重要说明：
 * - 使用 pairFor 函数计算交易对地址，需要正确的 init_code_hash
 * - 所有涉及 ETH 的操作都通过 WETH（Wrapped ETH）进行
 * - 支持多跳交换（通过多个交易对进行交换）
 */
contract UniswapV2Router02 is IUniswapV2Router02 {
    using SafeMath for uint;

    // Factory 合约地址（不可变，部署后无法修改）
    address public immutable override factory;
    
    // WETH 合约地址（Wrapped ETH，用于处理原生 ETH）
    address public immutable override WETH;

    /**
     * @notice 确保交易在截止时间之前执行
     * @param deadline 截止时间戳
     * @dev 防止交易在链上拥堵时执行过期的交易
     */
    modifier ensure(uint deadline) {
        require(deadline >= block.timestamp, 'UniswapV2Router: EXPIRED');
        _;
    }

    /**
     * @notice 构造函数
     * @param _factory Factory 合约地址
     * @param _WETH WETH 合约地址
     */
    constructor(address _factory, address _WETH) public {
        factory = _factory;
        WETH = _WETH;
    }

    /**
     * @notice 接收 ETH 的回退函数
     * @dev 只接受来自 WETH 合约的 ETH（当 WETH 被销毁时）
     */
    receive() external payable {
        assert(msg.sender == WETH); // only accept ETH via fallback from the WETH contract
    }

    // **** ADD LIQUIDITY ****

    /**
     * @notice 内部函数：计算添加流动性时需要的代币数量
     * @param tokenA 第一个代币地址
     * @param tokenB 第二个代币地址
     * @param amountADesired 期望的 tokenA 数量
     * @param amountBDesired 期望的 tokenB 数量
     * @param amountAMin tokenA 的最小数量（滑点保护）
     * @param amountBMin tokenB 的最小数量（滑点保护）
     * @return amountA 实际使用的 tokenA 数量
     * @return amountB 实际使用的 tokenB 数量
     * 
     * @dev 详细步骤：
     * 1. 如果交易对不存在，创建它
     * 2. 获取当前储备量
     * 3. 如果是首次添加流动性，使用期望数量
     * 4. 否则，根据当前比例计算最优数量
     * 5. 确保数量满足最小要求（滑点保护）
     */
    function _addLiquidity(
        address tokenA,
        address tokenB,
        uint amountADesired,
        uint amountBDesired,
        uint amountAMin,
        uint amountBMin
    ) internal virtual returns (uint amountA, uint amountB) {
        // 步骤 1: 如果交易对不存在，创建它
        if (IUniswapV2Factory(factory).getPair(tokenA, tokenB) == address(0)) {
            IUniswapV2Factory(factory).createPair(tokenA, tokenB);
        }
        
        // 步骤 2: 获取当前储备量
        (uint reserveA, uint reserveB) = UniswapV2Library.getReserves(factory, tokenA, tokenB);
        
        // 步骤 3: 根据是否有现有流动性，计算实际使用的数量
        if (reserveA == 0 && reserveB == 0) {
            // 步骤 3.1: 首次添加流动性，使用期望数量
            (amountA, amountB) = (amountADesired, amountBDesired);
        } else {
            // 步骤 3.2: 已有流动性，需要按比例添加
            // 计算基于 amountADesired 的最优 amountB
            uint amountBOptimal = UniswapV2Library.quote(amountADesired, reserveA, reserveB);
            
            if (amountBOptimal <= amountBDesired) {
                // 步骤 3.3: 如果最优 amountB 小于等于期望值，使用 amountADesired 和 amountBOptimal
                require(amountBOptimal >= amountBMin, 'UniswapV2Router: INSUFFICIENT_B_AMOUNT');
                (amountA, amountB) = (amountADesired, amountBOptimal);
            } else {
                // 步骤 3.4: 如果最优 amountB 大于期望值，需要减少 amountA
                // 计算基于 amountBDesired 的最优 amountA
                uint amountAOptimal = UniswapV2Library.quote(amountBDesired, reserveB, reserveA);
                assert(amountAOptimal <= amountADesired);
                require(amountAOptimal >= amountAMin, 'UniswapV2Router: INSUFFICIENT_A_AMOUNT');
                (amountA, amountB) = (amountAOptimal, amountBDesired);
            }
        }
    }

    /**
     * @notice 添加两个 ERC20 代币的流动性
     * @param tokenA 第一个代币地址
     * @param tokenB 第二个代币地址
     * @param amountADesired 期望的 tokenA 数量
     * @param amountBDesired 期望的 tokenB 数量
     * @param amountAMin tokenA 的最小数量
     * @param amountBMin tokenB 的最小数量
     * @param to LP token 的接收地址
     * @param deadline 交易截止时间
     * @return amountA 实际使用的 tokenA 数量
     * @return amountB 实际使用的 tokenB 数量
     * @return liquidity 铸造的 LP token 数量
     * 
     * @dev 详细步骤：
     * 1. 计算实际使用的代币数量
     * 2. 获取交易对地址
     * 3. 从用户转移代币到交易对
     * 4. 调用 Pair 的 mint 函数铸造 LP token
     */
    function addLiquidity(
        address tokenA,
        address tokenB,
        uint amountADesired,
        uint amountBDesired,
        uint amountAMin,
        uint amountBMin,
        address to,
        uint deadline
    ) external virtual override ensure(deadline) returns (uint amountA, uint amountB, uint liquidity) {
        // 步骤 1: 计算实际使用的代币数量
        (amountA, amountB) = _addLiquidity(tokenA, tokenB, amountADesired, amountBDesired, amountAMin, amountBMin);
        
        // 步骤 2: 使用 pairFor 计算交易对地址（需要正确的 init_code_hash）
        address pair = UniswapV2Library.pairFor(factory, tokenA, tokenB);
        
        // 步骤 3: 从用户转移代币到交易对
        TransferHelper.safeTransferFrom(tokenA, msg.sender, pair, amountA);
        TransferHelper.safeTransferFrom(tokenB, msg.sender, pair, amountB);
        
        // 步骤 4: 调用 Pair 的 mint 函数，铸造 LP token 给接收者
        liquidity = IUniswapV2Pair(pair).mint(to);
    }

    /**
     * @notice 添加 ERC20 代币和 ETH 的流动性
     * @param token ERC20 代币地址
     * @param amountTokenDesired 期望的代币数量
     * @param amountTokenMin 代币的最小数量
     * @param amountETHMin ETH 的最小数量
     * @param to LP token 的接收地址
     * @param deadline 交易截止时间
     * @return amountToken 实际使用的代币数量
     * @return amountETH 实际使用的 ETH 数量
     * @return liquidity 铸造的 LP token 数量
     * 
     * @dev 详细步骤：
     * 1. 计算实际使用的代币和 ETH 数量（ETH 通过 WETH 处理）
     * 2. 从用户转移代币到交易对
     * 3. 将 ETH 包装为 WETH 并转移到交易对
     * 4. 调用 Pair 的 mint 函数
     * 5. 如果有剩余的 ETH，退还给用户
     */
    function addLiquidityETH(
        address token,
        uint amountTokenDesired,
        uint amountTokenMin,
        uint amountETHMin,
        address to,
        uint deadline
    ) external virtual override payable ensure(deadline) returns (uint amountToken, uint amountETH, uint liquidity) {
        // 步骤 1: 计算实际使用的代币和 ETH 数量
        // 注意：这里使用 WETH 作为第二个代币
        (amountToken, amountETH) = _addLiquidity(
            token,
            WETH,
            amountTokenDesired,
            msg.value,
            amountTokenMin,
            amountETHMin
        );
        
        // 步骤 2: 获取交易对地址
        address pair = UniswapV2Library.pairFor(factory, token, WETH);
        
        // 步骤 3: 从用户转移代币到交易对
        TransferHelper.safeTransferFrom(token, msg.sender, pair, amountToken);
        
        // 步骤 4: 将 ETH 包装为 WETH
        IWETH(WETH).deposit{value: amountETH}();
        
        // 步骤 5: 将 WETH 转移到交易对
        assert(IWETH(WETH).transfer(pair, amountETH));
        
        // 步骤 6: 调用 Pair 的 mint 函数
        liquidity = IUniswapV2Pair(pair).mint(to);
        
        // 步骤 7: 如果有剩余的 ETH（因为实际使用的 ETH 可能少于 msg.value），退还给用户
        if (msg.value > amountETH) TransferHelper.safeTransferETH(msg.sender, msg.value - amountETH);
    }

    // **** REMOVE LIQUIDITY ****

    /**
     * @notice 移除两个 ERC20 代币的流动性
     * @param tokenA 第一个代币地址
     * @param tokenB 第二个代币地址
     * @param liquidity 要销毁的 LP token 数量
     * @param amountAMin tokenA 的最小数量
     * @param amountBMin tokenB 的最小数量
     * @param to 代币的接收地址
     * @param deadline 交易截止时间
     * @return amountA 返回的 tokenA 数量
     * @return amountB 返回的 tokenB 数量
     * 
     * @dev 详细步骤：
     * 1. 获取交易对地址
     * 2. 将 LP token 从用户转移到交易对
     * 3. 调用 Pair 的 burn 函数销毁 LP token 并返回代币
     * 4. 验证返回数量满足最小要求
     */
    function removeLiquidity(
        address tokenA,
        address tokenB,
        uint liquidity,
        uint amountAMin,
        uint amountBMin,
        address to,
        uint deadline
    ) public virtual override ensure(deadline) returns (uint amountA, uint amountB) {
        // 步骤 1: 获取交易对地址
        address pair = UniswapV2Library.pairFor(factory, tokenA, tokenB);
        
        // 步骤 2: 将 LP token 从用户转移到交易对（Pair 会销毁它们）
        // 使用 TransferHelper 安全地处理 transferFrom，检查返回值
        TransferHelper.safeTransferFrom(pair, msg.sender, pair, liquidity); // send liquidity to pair
        
        // 步骤 3: 调用 Pair 的 burn 函数，销毁 LP token 并返回代币
        (uint amount0, uint amount1) = IUniswapV2Pair(pair).burn(to);
        
        // 步骤 4: 确定 tokenA 和 tokenB 对应的 amount0 和 amount1
        (address token0,) = UniswapV2Library.sortTokens(tokenA, tokenB);
        (amountA, amountB) = tokenA == token0 ? (amount0, amount1) : (amount1, amount0);
        
        // 步骤 5: 验证返回数量满足最小要求
        require(amountA >= amountAMin, 'UniswapV2Router: INSUFFICIENT_A_AMOUNT');
        require(amountB >= amountBMin, 'UniswapV2Router: INSUFFICIENT_B_AMOUNT');
    }

    /**
     * @notice 移除 ERC20 代币和 ETH 的流动性
     * @param token ERC20 代币地址
     * @param liquidity 要销毁的 LP token 数量
     * @param amountTokenMin 代币的最小数量
     * @param amountETHMin ETH 的最小数量
     * @param to 代币的接收地址
     * @param deadline 交易截止时间
     * @return amountToken 返回的代币数量
     * @return amountETH 返回的 ETH 数量
     * 
     * @dev 详细步骤：
     * 1. 调用 removeLiquidity 移除流动性（代币先返回到 Router）
     * 2. 将代币转移给用户
     * 3. 将 WETH 提取为 ETH 并转移给用户
     */
    function removeLiquidityETH(
        address token,
        uint liquidity,
        uint amountTokenMin,
        uint amountETHMin,
        address to,
        uint deadline
    ) public virtual override ensure(deadline) returns (uint amountToken, uint amountETH) {
        // 步骤 1: 移除流动性，代币先返回到 Router 地址
        (amountToken, amountETH) = removeLiquidity(
            token,
            WETH,
            liquidity,
            amountTokenMin,
            amountETHMin,
            address(this),
            deadline
        );
        
        // 步骤 2: 将代币转移给用户
        TransferHelper.safeTransfer(token, to, amountToken);
        
        // 步骤 3: 将 WETH 提取为 ETH
        IWETH(WETH).withdraw(amountETH);
        
        // 步骤 4: 将 ETH 转移给用户
        TransferHelper.safeTransferETH(to, amountETH);
    }

    /**
     * @notice 使用 Permit 签名移除流动性（无需预先授权）
     * @dev 允许用户通过签名授权，无需先发送 approve 交易
     */
    function removeLiquidityWithPermit(
        address tokenA,
        address tokenB,
        uint liquidity,
        uint amountAMin,
        uint amountBMin,
        address to,
        uint deadline,
        bool approveMax, uint8 v, bytes32 r, bytes32 s
    ) external virtual override returns (uint amountA, uint amountB) {
        address pair = UniswapV2Library.pairFor(factory, tokenA, tokenB);
        uint value = approveMax ? uint(-1) : liquidity;
        IUniswapV2Pair(pair).permit(msg.sender, address(this), value, deadline, v, r, s);
        (amountA, amountB) = removeLiquidity(tokenA, tokenB, liquidity, amountAMin, amountBMin, to, deadline);
    }

    /**
     * @notice 使用 Permit 签名移除 ETH 流动性
     */
    function removeLiquidityETHWithPermit(
        address token,
        uint liquidity,
        uint amountTokenMin,
        uint amountETHMin,
        address to,
        uint deadline,
        bool approveMax, uint8 v, bytes32 r, bytes32 s
    ) external virtual override returns (uint amountToken, uint amountETH) {
        address pair = UniswapV2Library.pairFor(factory, token, WETH);
        uint value = approveMax ? uint(-1) : liquidity;
        IUniswapV2Pair(pair).permit(msg.sender, address(this), value, deadline, v, r, s);
        (amountToken, amountETH) = removeLiquidityETH(token, liquidity, amountTokenMin, amountETHMin, to, deadline);
    }

    // **** REMOVE LIQUIDITY (supporting fee-on-transfer tokens) ****

    /**
     * @notice 移除 ETH 流动性（支持税费代币）
     * @dev 对于在转账时收取费用的代币，需要特殊处理
     * 因为实际收到的代币数量可能少于预期
     */
    function removeLiquidityETHSupportingFeeOnTransferTokens(
        address token,
        uint liquidity,
        uint amountTokenMin,
        uint amountETHMin,
        address to,
        uint deadline
    ) public virtual override ensure(deadline) returns (uint amountETH) {
        // 移除流动性，代币先返回到 Router
        (, amountETH) = removeLiquidity(
            token,
            WETH,
            liquidity,
            amountTokenMin,
            amountETHMin,
            address(this),
            deadline
        );
        
        // 转移所有收到的代币（可能少于预期，因为税费）
        TransferHelper.safeTransfer(token, to, IERC20(token).balanceOf(address(this)));
        
        // 提取并转移 ETH
        IWETH(WETH).withdraw(amountETH);
        TransferHelper.safeTransferETH(to, amountETH);
    }

    function removeLiquidityETHWithPermitSupportingFeeOnTransferTokens(
        address token,
        uint liquidity,
        uint amountTokenMin,
        uint amountETHMin,
        address to,
        uint deadline,
        bool approveMax, uint8 v, bytes32 r, bytes32 s
    ) external virtual override returns (uint amountETH) {
        address pair = UniswapV2Library.pairFor(factory, token, WETH);
        uint value = approveMax ? uint(-1) : liquidity;
        IUniswapV2Pair(pair).permit(msg.sender, address(this), value, deadline, v, r, s);
        amountETH = removeLiquidityETHSupportingFeeOnTransferTokens(
            token, liquidity, amountTokenMin, amountETHMin, to, deadline
        );
    }

    // **** SWAP ****

    /**
     * @notice 内部函数：执行多跳交换
     * @param amounts 每个交易对的输入/输出数量数组
     * @param path 交换路径（代币地址数组）
     * @param _to 最终接收代币的地址
     * @dev 详细步骤：
     * 1. 遍历路径中的每个交易对
     * 2. 确定输入和输出代币
     * 3. 确定输出数量（amount0Out 或 amount1Out）
     * 4. 确定接收地址（如果是中间交易对，发送到下一个交易对；否则发送到最终地址）
     * 5. 调用 Pair 的 swap 函数
     */
    function _swap(uint[] memory amounts, address[] memory path, address _to) internal virtual {
        // 遍历路径中的每个交易对
        for (uint i; i < path.length - 1; i++) {
            // 步骤 1: 确定当前交易对的输入和输出代币
            (address input, address output) = (path[i], path[i + 1]);
            
            // 步骤 2: 对代币地址进行排序，确定 token0
            (address token0,) = UniswapV2Library.sortTokens(input, output);
            
            // 步骤 3: 获取输出数量
            uint amountOut = amounts[i + 1];
            
            // 步骤 4: 确定 amount0Out 和 amount1Out
            // 如果 input 是 token0，则输出是 token1（amount1Out）
            // 如果 input 是 token1，则输出是 token0（amount0Out）
            (uint amount0Out, uint amount1Out) = input == token0 ? (uint(0), amountOut) : (amountOut, uint(0));
            
            // 步骤 5: 确定接收地址
            // 如果不是最后一个交易对，发送到下一个交易对
            // 否则发送到最终接收地址
            address to = i < path.length - 2 ? UniswapV2Library.pairFor(factory, output, path[i + 2]) : _to;
            
            // 步骤 6: 调用 Pair 的 swap 函数执行交换
            IUniswapV2Pair(UniswapV2Library.pairFor(factory, input, output)).swap(
                amount0Out, amount1Out, to, new bytes(0)
            );
        }
    }

    /**
     * @notice 精确输入代币数量，交换代币
     * @param amountIn 输入的代币数量
     * @param amountOutMin 最小输出数量（滑点保护）
     * @param path 交换路径
     * @param to 接收输出代币的地址
     * @param deadline 交易截止时间
     * @return amounts 每个交易对的输入/输出数量数组
     * 
     * @dev 详细步骤：
     * 1. 计算路径中每个交易对的输出数量
     * 2. 验证最终输出数量满足最小要求
     * 3. 从用户转移输入代币到第一个交易对
     * 4. 执行交换
     */
    function swapExactTokensForTokens(
        uint amountIn,
        uint amountOutMin,
        address[] calldata path,
        address to,
        uint deadline
    ) external virtual override ensure(deadline) returns (uint[] memory amounts) {
        // 步骤 1: 计算路径中每个交易对的输出数量
        amounts = UniswapV2Library.getAmountsOut(factory, amountIn, path);
        
        // 步骤 2: 验证最终输出数量满足最小要求
        require(amounts[amounts.length - 1] >= amountOutMin, 'UniswapV2Router: INSUFFICIENT_OUTPUT_AMOUNT');
        
        // 步骤 3: 从用户转移输入代币到第一个交易对
        TransferHelper.safeTransferFrom(
            path[0], msg.sender, UniswapV2Library.pairFor(factory, path[0], path[1]), amounts[0]
        );
        
        // 步骤 4: 执行交换
        _swap(amounts, path, to);
    }

    /**
     * @notice 精确输出代币数量，交换代币
     * @param amountOut 期望的输出代币数量
     * @param amountInMax 最大输入数量
     * @param path 交换路径
     * @param to 接收输出代币的地址
     * @param deadline 交易截止时间
     * @return amounts 每个交易对的输入/输出数量数组
     */
    function swapTokensForExactTokens(
        uint amountOut,
        uint amountInMax,
        address[] calldata path,
        address to,
        uint deadline
    ) external virtual override ensure(deadline) returns (uint[] memory amounts) {
        // 计算需要的输入数量
        amounts = UniswapV2Library.getAmountsIn(factory, amountOut, path);
        
        // 验证输入数量不超过最大值
        require(amounts[0] <= amountInMax, 'UniswapV2Router: EXCESSIVE_INPUT_AMOUNT');
        
        // 转移代币并执行交换
        TransferHelper.safeTransferFrom(
            path[0], msg.sender, UniswapV2Library.pairFor(factory, path[0], path[1]), amounts[0]
        );
        _swap(amounts, path, to);
    }

    /**
     * @notice 精确输入 ETH 数量，交换为代币
     * @dev 使用 msg.value 作为输入，通过 WETH 处理
     */
    function swapExactETHForTokens(uint amountOutMin, address[] calldata path, address to, uint deadline)
        external
        virtual
        override
        payable
        ensure(deadline)
        returns (uint[] memory amounts)
    {
        // 验证路径的第一个代币是 WETH
        require(path[0] == WETH, 'UniswapV2Router: INVALID_PATH');
        
        // 计算输出数量
        amounts = UniswapV2Library.getAmountsOut(factory, msg.value, path);
        require(amounts[amounts.length - 1] >= amountOutMin, 'UniswapV2Router: INSUFFICIENT_OUTPUT_AMOUNT');
        
        // 将 ETH 包装为 WETH
        IWETH(WETH).deposit{value: amounts[0]}();
        
        // 将 WETH 转移到第一个交易对
        assert(IWETH(WETH).transfer(UniswapV2Library.pairFor(factory, path[0], path[1]), amounts[0]));
        
        // 执行交换
        _swap(amounts, path, to);
    }

    /**
     * @notice 精确输出代币数量，用代币交换 ETH
     */
    function swapTokensForExactETH(uint amountOut, uint amountInMax, address[] calldata path, address to, uint deadline)
        external
        virtual
        override
        ensure(deadline)
        returns (uint[] memory amounts)
    {
        require(path[path.length - 1] == WETH, 'UniswapV2Router: INVALID_PATH');
        amounts = UniswapV2Library.getAmountsIn(factory, amountOut, path);
        require(amounts[0] <= amountInMax, 'UniswapV2Router: EXCESSIVE_INPUT_AMOUNT');
        TransferHelper.safeTransferFrom(
            path[0], msg.sender, UniswapV2Library.pairFor(factory, path[0], path[1]), amounts[0]
        );
        _swap(amounts, path, address(this));
        IWETH(WETH).withdraw(amounts[amounts.length - 1]);
        TransferHelper.safeTransferETH(to, amounts[amounts.length - 1]);
    }

    /**
     * @notice 精确输入代币数量，交换为 ETH
     */
    function swapExactTokensForETH(uint amountIn, uint amountOutMin, address[] calldata path, address to, uint deadline)
        external
        virtual
        override
        ensure(deadline)
        returns (uint[] memory amounts)
    {
        require(path[path.length - 1] == WETH, 'UniswapV2Router: INVALID_PATH');
        amounts = UniswapV2Library.getAmountsOut(factory, amountIn, path);
        require(amounts[amounts.length - 1] >= amountOutMin, 'UniswapV2Router: INSUFFICIENT_OUTPUT_AMOUNT');
        TransferHelper.safeTransferFrom(
            path[0], msg.sender, UniswapV2Library.pairFor(factory, path[0], path[1]), amounts[0]
        );
        _swap(amounts, path, address(this));
        IWETH(WETH).withdraw(amounts[amounts.length - 1]);
        TransferHelper.safeTransferETH(to, amounts[amounts.length - 1]);
    }

    /**
     * @notice 精确输出 ETH 数量，用 ETH 交换代币
     */
    function swapETHForExactTokens(uint amountOut, address[] calldata path, address to, uint deadline)
        external
        virtual
        override
        payable
        ensure(deadline)
        returns (uint[] memory amounts)
    {
        require(path[0] == WETH, 'UniswapV2Router: INVALID_PATH');
        amounts = UniswapV2Library.getAmountsIn(factory, amountOut, path);
        require(amounts[0] <= msg.value, 'UniswapV2Router: EXCESSIVE_INPUT_AMOUNT');
        IWETH(WETH).deposit{value: amounts[0]}();
        assert(IWETH(WETH).transfer(UniswapV2Library.pairFor(factory, path[0], path[1]), amounts[0]));
        _swap(amounts, path, to);
        // refund dust eth, if any
        if (msg.value > amounts[0]) TransferHelper.safeTransferETH(msg.sender, msg.value - amounts[0]);
    }

    // **** SWAP (supporting fee-on-transfer tokens) ****

    /**
     * @notice 内部函数：执行多跳交换（支持税费代币）
     * @dev 对于税费代币，需要从实际余额计算输入数量，而不是使用储备量
     */
    function _swapSupportingFeeOnTransferTokens(address[] memory path, address _to) internal virtual {
        for (uint i; i < path.length - 1; i++) {
            (address input, address output) = (path[i], path[i + 1]);
            (address token0,) = UniswapV2Library.sortTokens(input, output);
            IUniswapV2Pair pair = IUniswapV2Pair(UniswapV2Library.pairFor(factory, input, output));
            uint amountInput;
            uint amountOutput;
            { // scope to avoid stack too deep errors
            (uint reserve0, uint reserve1,) = pair.getReserves();
            (uint reserveInput, uint reserveOutput) = input == token0 ? (reserve0, reserve1) : (reserve1, reserve0);
            // 从实际余额计算输入数量（考虑了税费）
            amountInput = IERC20(input).balanceOf(address(pair)).sub(reserveInput);
            amountOutput = UniswapV2Library.getAmountOut(amountInput, reserveInput, reserveOutput);
            }
            (uint amount0Out, uint amount1Out) = input == token0 ? (uint(0), amountOutput) : (amountOutput, uint(0));
            address to = i < path.length - 2 ? UniswapV2Library.pairFor(factory, output, path[i + 2]) : _to;
            pair.swap(amount0Out, amount1Out, to, new bytes(0));
        }
    }

    /**
     * @notice 精确输入代币数量，交换代币（支持税费代币）
     * @dev 通过比较交换前后的余额来验证输出数量
     */
    function swapExactTokensForTokensSupportingFeeOnTransferTokens(
        uint amountIn,
        uint amountOutMin,
        address[] calldata path,
        address to,
        uint deadline
    ) external virtual override ensure(deadline) {
        TransferHelper.safeTransferFrom(
            path[0], msg.sender, UniswapV2Library.pairFor(factory, path[0], path[1]), amountIn
        );
        uint balanceBefore = IERC20(path[path.length - 1]).balanceOf(to);
        _swapSupportingFeeOnTransferTokens(path, to);
        require(
            IERC20(path[path.length - 1]).balanceOf(to).sub(balanceBefore) >= amountOutMin,
            'UniswapV2Router: INSUFFICIENT_OUTPUT_AMOUNT'
        );
    }

    function swapExactETHForTokensSupportingFeeOnTransferTokens(
        uint amountOutMin,
        address[] calldata path,
        address to,
        uint deadline
    )
        external
        virtual
        override
        payable
        ensure(deadline)
    {
        require(path[0] == WETH, 'UniswapV2Router: INVALID_PATH');
        uint amountIn = msg.value;
        IWETH(WETH).deposit{value: amountIn}();
        assert(IWETH(WETH).transfer(UniswapV2Library.pairFor(factory, path[0], path[1]), amountIn));
        uint balanceBefore = IERC20(path[path.length - 1]).balanceOf(to);
        _swapSupportingFeeOnTransferTokens(path, to);
        require(
            IERC20(path[path.length - 1]).balanceOf(to).sub(balanceBefore) >= amountOutMin,
            'UniswapV2Router: INSUFFICIENT_OUTPUT_AMOUNT'
        );
    }

    function swapExactTokensForETHSupportingFeeOnTransferTokens(
        uint amountIn,
        uint amountOutMin,
        address[] calldata path,
        address to,
        uint deadline
    )
        external
        virtual
        override
        ensure(deadline)
    {
        require(path[path.length - 1] == WETH, 'UniswapV2Router: INVALID_PATH');
        TransferHelper.safeTransferFrom(
            path[0], msg.sender, UniswapV2Library.pairFor(factory, path[0], path[1]), amountIn
        );
        _swapSupportingFeeOnTransferTokens(path, address(this));
        uint amountOut = IERC20(WETH).balanceOf(address(this));
        require(amountOut >= amountOutMin, 'UniswapV2Router: INSUFFICIENT_OUTPUT_AMOUNT');
        IWETH(WETH).withdraw(amountOut);
        TransferHelper.safeTransferETH(to, amountOut);
    }

    // **** LIBRARY FUNCTIONS ****

    function quote(uint amountA, uint reserveA, uint reserveB) public pure virtual override returns (uint amountB) {
        return UniswapV2Library.quote(amountA, reserveA, reserveB);
    }

    function getAmountOut(uint amountIn, uint reserveIn, uint reserveOut)
        public
        pure
        virtual
        override
        returns (uint amountOut)
    {
        return UniswapV2Library.getAmountOut(amountIn, reserveIn, reserveOut);
    }

    function getAmountIn(uint amountOut, uint reserveIn, uint reserveOut)
        public
        pure
        virtual
        override
        returns (uint amountIn)
    {
        return UniswapV2Library.getAmountIn(amountOut, reserveIn, reserveOut);
    }

    function getAmountsOut(uint amountIn, address[] memory path)
        public
        view
        virtual
        override
        returns (uint[] memory amounts)
    {
        return UniswapV2Library.getAmountsOut(factory, amountIn, path);
    }

    function getAmountsIn(uint amountOut, address[] memory path)
        public
        view
        virtual
        override
        returns (uint[] memory amounts)
    {
        return UniswapV2Library.getAmountsIn(factory, amountOut, path);
    }
}

