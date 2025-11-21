#!/bin/bash

# Uniswap V2 部署脚本 - 方案1验收测试
# 使用 forge create 命令部署

set -e  # 遇到错误立即退出

echo "=== Uniswap V2 Deployment Script (Solution 1) ==="
echo ""

# 检查 Anvil 是否运行
if ! curl -s http://localhost:8545 > /dev/null; then
    echo "❌ Error: Anvil is not running on http://localhost:8545"
    echo "Please start Anvil first: anvil"
    exit 1
fi

# 设置环境变量（使用 Anvil 默认账户）
export PRIVATE_KEY=${PRIVATE_KEY:-0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80}
export FEE_TO_SETTER=${FEE_TO_SETTER:-0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266}
export WETH_ADDRESS=${WETH_ADDRESS:-0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2}

echo "Configuration:"
echo "  Private Key: ${PRIVATE_KEY:0:10}..."
echo "  Fee To Setter: $FEE_TO_SETTER"
echo "  WETH Address: $WETH_ADDRESS"
echo ""

# 步骤 1: 部署 Factory
echo "=== Step 1: Deploying Factory ==="
# 注意：forge create 的 --unlocked 标志可能不稳定
# 优先使用私钥方式，如果未提供私钥则使用默认 Anvil 私钥
if [ -z "$PRIVATE_KEY" ] || [ ${#PRIVATE_KEY} -ne 66 ] || [[ $PRIVATE_KEY != 0x* ]]; then
    echo "Using default Anvil private key..."
    export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
fi

echo "Using private key for deployment..."
FACTORY_OUTPUT=$(forge create src/UniswapV2Factory.sol:UniswapV2Factory \
  --constructor-args $FEE_TO_SETTER \
  --rpc-url http://localhost:8545 \
  --private-key $PRIVATE_KEY 2>&1)

# 提取 Factory 地址
FACTORY_ADDRESS=$(echo "$FACTORY_OUTPUT" | grep -oP "Deployed to: \K0x[a-fA-F0-9]{40}" || echo "")

if [ -z "$FACTORY_ADDRESS" ]; then
    echo "❌ Factory deployment failed"
    echo "$FACTORY_OUTPUT"
    exit 1
fi

echo "✅ Factory deployed at: $FACTORY_ADDRESS"
export FACTORY_ADDRESS
echo ""

# 步骤 2: 计算 init_code_hash
echo "=== Step 2: Calculating init_code_hash ==="
forge script script/CalculateInitCodeHash.s.sol:CalculateInitCodeHash --via-ir 2>&1 | grep -A 20 "Init Code Hash" || true
echo ""

# 步骤 3: 提示更新 init_code_hash
echo "=== Step 3: Update init_code_hash ==="
echo "⚠️  IMPORTANT: Please update the init_code_hash in src/libraries/UniswapV2Library.sol"
echo "   Then press Enter to continue..."
read -r
echo ""

# 步骤 4: 部署 Router
echo "=== Step 4: Deploying Router ==="
# 使用与 Factory 相同的部署方式
if [ -z "$PRIVATE_KEY" ] || [ ${#PRIVATE_KEY} -ne 66 ] || [[ $PRIVATE_KEY != 0x* ]]; then
    export PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
fi

ROUTER_OUTPUT=$(forge create src/UniswapV2Router02.sol:UniswapV2Router02 \
  --constructor-args $FACTORY_ADDRESS $WETH_ADDRESS \
  --rpc-url http://localhost:8545 \
  --private-key $PRIVATE_KEY \
  --via-ir 2>&1)

# 提取 Router 地址
ROUTER_ADDRESS=$(echo "$ROUTER_OUTPUT" | grep -oP "Deployed to: \K0x[a-fA-F0-9]{40}" || echo "")

if [ -z "$ROUTER_ADDRESS" ]; then
    echo "❌ Router deployment failed"
    echo "$ROUTER_OUTPUT"
    exit 1
fi

echo "✅ Router deployed at: $ROUTER_ADDRESS"
export ROUTER_ADDRESS
echo ""

# 步骤 5: 验证部署
echo "=== Step 5: Verifying Deployment ==="
forge script script/VerifyDeployment.s.sol:VerifyDeployment \
  --rpc-url http://localhost:8545 2>&1

echo ""
echo "=== ✅ Deployment Complete ==="
echo "Factory:  $FACTORY_ADDRESS"
echo "Router:   $ROUTER_ADDRESS"
echo ""
echo "To verify manually:"
echo "  cast call $FACTORY_ADDRESS \"allPairsLength()(uint256)\""
echo "  cast call $ROUTER_ADDRESS \"factory()(address)\""

