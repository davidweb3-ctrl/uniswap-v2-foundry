# Uniswap V2 Foundry 项目

这是一个基于 Foundry 的 Uniswap V2 核心及周边代码的学习和分析项目。项目包含了对 Uniswap V2 主要合约的详细注释、部署脚本以及深入的技术分析文章。

## 项目概述

本项目旨在：
- 📖 深入理解 Uniswap V2 的工作原理和实现细节
- 💻 提供带详细注释的源代码，便于学习
- 🚀 提供完整的部署脚本，支持在 Anvil 本地测试网络部署
- 📝 分享对 Uniswap V2 的技术分析和个人见解

## 项目结构

```
uniswap-v2-foundry/
├── src/                          # 源代码目录
│   ├── interfaces/              # 接口定义
│   ├── libraries/               # 工具库
│   ├── UniswapV2Factory.sol     # Factory 合约（带详细注释）
│   ├── UniswapV2Pair.sol        # Pair 合约（带详细注释）
│   └── UniswapV2Router02.sol   # Router 合约（带详细注释）
├── script/                      # 部署脚本
│   ├── Deploy.s.sol             # Factory 部署脚本
│   ├── DeployPeriphery.s.sol   # Router 部署脚本
│   ├── CalculateInitCodeHash.s.sol  # 计算 init_code_hash
│   └── DeployAll.s.sol         # 一键部署脚本
├── docs/                        # 文档目录
│   └── uniswap-v2-analysis.md  # Uniswap V2 深度解析文章
├── lib/                         # 依赖库
│   ├── v2-core/                 # Uniswap V2 核心合约
│   └── v2-periphery/            # Uniswap V2 周边合约
└── README.md                    # 本文件
```

## 快速开始

### 前置要求

- [Foundry](https://book.getfoundry.sh/getting-started/installation) (最新版本)
- Git

### 安装依赖

```bash
# 克隆项目（如果还没有）
git clone <your-repo-url>
cd uniswap-v2-foundry

# 安装依赖（已通过 forge install 安装）
# 依赖包括：
# - Uniswap/v2-core
# - Uniswap/v2-periphery
```

### 编译项目

**推荐方式：使用编译脚本（自动过滤 note 级别警告）**

```bash
# 使用编译脚本（推荐，自动过滤 note 警告）
./scripts/build.sh --skip script

# 或者编译所有文件
./scripts/build.sh --via-ir
```

**直接使用 forge build（会显示所有警告）**

```bash
# 方式 1: 只编译合约，跳过脚本（推荐日常开发）
forge build --skip script

# 方式 2: 编译所有文件，包括脚本（需要 --via-ir）
forge build --via-ir
```

**注意**：直接使用 `forge build` 会显示很多 note 级别的 lint 警告（代码风格建议），这些警告来自 Uniswap V2 的原始代码，不影响功能。使用 `./scripts/build.sh` 可以自动过滤这些警告。详见 [编译警告说明](./docs/lint-warnings.md)。

**重要说明**：

1. **`--skip script`**（不带斜杠）：
   - ✅ 只编译合约文件，跳过脚本
   - ✅ 避免版本冲突
   - ✅ 适合日常开发

2. **`--via-ir`**：
   - ✅ 编译所有文件（包括脚本）
   - ⚠️ 可能显示版本冲突警告，但会成功编译
   - ✅ 适合完整编译

**注意**：`--skip script/`（带斜杠）不会工作，必须使用 `--skip script`。

如果不使用上述方式，会遇到版本冲突错误：
```
Error: Found incompatible versions:
script/CalculateInitCodeHash.s.sol >=0.6.2, <0.9.0 imports:
  src/helpers/InitCodeHashCalculator.sol =0.5.16
```

详见 [--skip 使用说明](./docs/skip-not-working.md)。

**其他解决方案**：除了使用 `--skip script` 或 `--via-ir`，还有其他方案可以避免版本冲突，详见 [版本冲突的其他解决方案](./docs/version-conflict-alternative-solutions.md)。

**推荐**：使用 `forge create` 命令部署可以完全避免版本警告。详见 [部署指南](./docs/deployment-guide.md) 和 [版本警告说明](./docs/version-warnings-summary.md)。

### 运行测试

```bash
forge test
```

## 部署到 Anvil

### 完整部署流程

#### 1. 启动 Anvil

```bash
anvil
```

Anvil 会在 `http://localhost:8545` 启动一个本地测试网络。

#### 2. 设置环境变量

```bash
# 使用 Anvil 默认账户（推荐用于测试）
export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
export FEE_TO_SETTER=0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266
export WETH_ADDRESS=0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2  # Anvil 预部署的 WETH
```

#### 3. 部署 Factory 合约

**推荐方法：使用 `forge create`（✅ 方案1，避免版本兼容性问题）**

**快速部署（使用脚本）**：
```bash
# 启动 Anvil 后运行
./script/deploy.sh
```

**手动部署**：

**方式 1: 使用 --unlocked（推荐，Anvil 默认账户已解锁）**
```bash
export FEE_TO_SETTER=0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266  # Anvil 默认账户
export ETH_FROM=$FEE_TO_SETTER  # 设置发送者地址

# 部署 Factory
forge create src/UniswapV2Factory.sol:UniswapV2Factory \
  --constructor-args $FEE_TO_SETTER \
  --rpc-url http://localhost:8545 \
  --unlocked
```

**方式 2: 使用 --private-key**
```bash
# 设置环境变量（私钥必须以 0x 开头，66 字符）
export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
export FEE_TO_SETTER=0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266

# 部署 Factory
forge create src/UniswapV2Factory.sol:UniswapV2Factory \
  --constructor-args $FEE_TO_SETTER \
  --rpc-url http://localhost:8545 \
  --private-key $PRIVATE_KEY
```

**注意**：如果遇到 "Error accessing local wallet" 错误，请使用方式 1（--unlocked），或检查私钥格式。详见 [私钥访问错误修复](./docs/deployment-private-key-fix.md)

**备选方法：使用脚本（需要 `--via-ir`，可能有版本警告）**

```bash
forge script script/Deploy.s.sol:Deploy \
  --via-ir \
  --rpc-url http://localhost:8545 \
  --broadcast
```

**注意**：
- ✅ **方案1（推荐）**：使用 `forge create` 可以完全避免版本兼容性问题
- ⚠️ 备选方案：使用脚本需要 `--via-ir` 标志，可能仍有版本警告（可忽略）
- 详细部署指南请参考 [部署指南](./docs/deployment-guide.md)
- 验收测试请参考 [方案1验收文档](./docs/solution1-acceptance.md)

### 4. 计算并更新 init_code_hash

**重要**：部署 Factory 后，需要计算并更新 `src/libraries/UniswapV2Library.sol` 中的 `init_code_hash`。

**计算 init_code_hash**：

```bash
# 使用 Solidity 脚本计算（需要 --via-ir）
forge script script/CalculateInitCodeHash.s.sol:CalculateInitCodeHash --via-ir
```

**更新 Library**：将脚本输出的新值更新到 `UniswapV2Library.sol` 的 `pairFor` 函数中，替换：
```solidity
hex'96e8ac4277198ff8b6f785478aa9a39f403cb768dd02cbee326c3e7da348845f'
```

**注意**：
- `init_code_hash` 是 `UniswapV2Pair` 合约创建字节码的 keccak256 哈希值
- 如果 Pair 合约的字节码发生变化，`init_code_hash` 也会变化
- 必须确保 Library 中的 `init_code_hash` 与实际部署的 Pair 合约匹配

### 5. 部署 Router 合约

**推荐方法：使用 `forge create`**

```bash
# 设置 Factory 和 WETH 地址
export FACTORY_ADDRESS=<factory_address>
export WETH_ADDRESS=0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2  # Anvil 预部署的 WETH

# 部署 Router
forge create src/UniswapV2Router02.sol:UniswapV2Router02 \
  --constructor-args $FACTORY_ADDRESS $WETH_ADDRESS \
  --rpc-url http://localhost:8545 \
  --private-key $PRIVATE_KEY \
  --via-ir
```

**或者使用脚本**

```bash
forge script script/DeployPeriphery.s.sol:DeployPeriphery \
  --via-ir \
  --rpc-url http://localhost:8545 \
  --broadcast
```

### 6. 验证部署

部署完成后，可以使用 Cast 验证合约：

```bash
# 检查 Factory
cast call <factory_address> "allPairsLength()(uint256)"

# 检查 Router
cast call <router_address> "factory()(address)"
cast call <router_address> "WETH()(address)"
```

## 核心合约说明

### UniswapV2Factory

工厂合约，负责创建和管理交易对。

**主要功能**：
- `createPair`: 创建新的交易对（使用 CREATE2）
- `getPair`: 查询交易对地址
- `setFeeTo`: 设置协议费用接收地址

### UniswapV2Pair

交易对合约，实现 AMM 的核心逻辑。

**主要功能**：
- `mint`: 添加流动性，铸造 LP token
- `burn`: 移除流动性，销毁 LP token
- `swap`: 执行代币交换
- `getReserves`: 获取当前储备量

**核心机制**：
- 恒定乘积公式：`reserve0 * reserve1 = k`
- 手续费：0.3%
- 价格预言机：累积价格（Cumulative Price）

### UniswapV2Router02

路由器合约，提供用户友好的接口。

**主要功能**：
- 添加/移除流动性（支持 ERC20/ERC20 和 ERC20/ETH）
- 代币交换（支持多种模式和多跳交换）
- 支持税费代币和 Permit 功能

## 重要说明

### init_code_hash

`init_code_hash` 是 UniswapV2Pair 合约创建字节码的 keccak256 哈希值，用于在 `pairFor` 函数中计算交易对的 CREATE2 地址。

**为什么重要**：
- 如果 `init_code_hash` 不正确，Router 无法正确计算交易对地址
- 每次部署新的 Pair 合约时，如果字节码不同，`init_code_hash` 也会不同
- **必须确保 Library 中的 `init_code_hash` 与实际部署的 Pair 合约匹配**

**如何计算**：
```bash
forge script script/CalculateInitCodeHash.s.sol:CalculateInitCodeHash
```

## 技术分析文章

详细的技术分析文章请查看：[Uniswap V2 深度解析](./docs/uniswap-v2-analysis.md)

文章内容包括：
- 核心架构和机制
- 关键合约解析
- 安全特性分析
- 价格预言机原理
- 个人见解与学习收获

## 代码注释

所有主要合约都添加了详细的中文注释，包括：
- 函数功能说明
- 参数和返回值说明
- 详细的执行步骤
- 数学公式解释
- 安全考虑

## 开发工具

### Foundry 命令

```bash
# 编译
forge build

# 测试
forge test

# 格式化代码
forge fmt

# Gas 快照
forge snapshot

# 运行脚本
forge script script/Deploy.s.sol:Deploy --rpc-url <rpc_url>

# 部署（需要 --broadcast）
forge script script/Deploy.s.sol:Deploy \
  --rpc-url <rpc_url> \
  --broadcast \
  --private-key <private_key>
```

### Anvil 命令

```bash
# 启动本地节点
anvil

# 指定端口
anvil --port 8545

# 查看帮助
anvil --help
```

## 贡献

欢迎提交 Issue 和 Pull Request！

## 许可证

本项目仅用于学习和研究目的。Uniswap V2 的原始代码遵循其原始许可证。

## GitHub 代码链接

本项目代码已上传至 GitHub：

**GitHub 仓库**: `https://github.com/<your-username>/uniswap-v2-foundry`

（请将 `<your-username>` 替换为实际的 GitHub 用户名）

### 主要文件

- **核心合约（带详细注释）**:
  - [UniswapV2Factory.sol](src/UniswapV2Factory.sol)
  - [UniswapV2Pair.sol](src/UniswapV2Pair.sol)
  - [UniswapV2Router02.sol](src/UniswapV2Router02.sol)

- **部署脚本**:
  - [deploy.sh](script/deploy.sh) - 自动化部署脚本
  - [Deploy.s.sol](script/Deploy.s.sol) - Factory 部署脚本
  - [DeployPeriphery.s.sol](script/DeployPeriphery.s.sol) - Router 部署脚本
  - [CalculateInitCodeHash.s.sol](script/CalculateInitCodeHash.s.sol) - init_code_hash 计算脚本
  - [VerifyDeployment.s.sol](script/VerifyDeployment.s.sol) - 部署验证脚本

- **文档**:
  - [Uniswap V2 深度解析](./docs/uniswap-v2-analysis.md) - 技术分析文章
  - [部署指南](./docs/deployment-guide.md) - 详细部署说明
  - [方案1验收文档](./docs/solution1-acceptance.md) - 验收测试文档

## 文章链接

### 技术分析文章

📝 **[Uniswap V2 深度解析：从代码到机制](./docs/uniswap-v2-analysis.md)**

本文深入分析了 Uniswap V2 的核心机制和实现细节，包括：

- **核心架构**：Factory、Pair、Router 的设计和交互
- **核心机制**：恒定乘积公式、流动性管理、交换机制
- **关键合约解析**：每个主要合约的详细代码解读
- **安全特性**：重入保护、溢出保护、滑点保护等
- **价格预言机**：累积价格和 TWAP 的实现原理
- **个人见解**：设计优雅性、Gas 优化技巧、学习收获

### 其他文档

- [部署指南](./docs/deployment-guide.md) - 完整的部署流程说明
- [版本兼容性说明](./docs/version-compatibility.md) - Solidity 版本问题说明
- [编译问题解决方案](./docs/compilation-solution.md) - 编译问题的详细解决方案
- [方案1验收文档](./docs/solution1-acceptance.md) - 使用 forge create 部署的验收测试

## 相关链接

- [Uniswap V2 Core GitHub](https://github.com/Uniswap/v2-core)
- [Uniswap V2 Periphery GitHub](https://github.com/Uniswap/v2-periphery)
- [Uniswap V2 文档](https://docs.uniswap.org/contracts/v2/overview)
- [Foundry 文档](https://book.getfoundry.sh/)

## 作者

本项目旨在深入学习和理解 Uniswap V2 的工作原理，通过详细的代码注释和技术分析文章，帮助开发者更好地理解 AMM 协议的设计和实现。

---

**免责声明**：本项目仅用于教育和学习目的。在生产环境中使用前，请进行充分的安全审计和测试。
