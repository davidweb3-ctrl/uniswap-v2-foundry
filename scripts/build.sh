#!/bin/bash
# 编译脚本：自动过滤掉 note 级别的 lint 警告
# 使用方法: ./scripts/build.sh [forge build 的其他参数]
#
# 示例:
#   ./scripts/build.sh --skip script
#   ./scripts/build.sh --via-ir
#   ./scripts/build.sh

set -e

# 执行编译，过滤掉 note 级别的警告
# 使用临时文件来捕获退出码
TEMP_OUTPUT=$(mktemp)
trap "rm -f $TEMP_OUTPUT" EXIT

# 执行编译，保存输出和退出码
set +e
forge build "$@" > "$TEMP_OUTPUT" 2>&1
EXIT_CODE=$?
set -e

# 过滤掉 note 级别的警告
# 使用 sed 来删除包含 note[ 的行及其后续的代码行和 help 行
sed '/note\[/,/^[[:space:]]*$/d' "$TEMP_OUTPUT" | \
sed '/= help:.*forge-lint/d' || true

# 返回 forge build 的原始退出码
exit $EXIT_CODE

