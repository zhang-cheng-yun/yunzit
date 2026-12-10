#!/bin/bash
# yunzit 安装脚本
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$SCRIPT_DIR/yunzit"
DEST_DIR="$HOME/bin"
DEST="$DEST_DIR/yunzit"

echo "yunzit 安装脚本"
echo "----------------------------------------"

# 1. 检查源文件
if [ ! -f "$SRC" ]; then
  echo "[error] 找不到源文件: $SRC" >&2
  exit 1
fi

# 2. 创建 ~/bin
if [ ! -d "$DEST_DIR" ]; then
  echo "[1/4] 创建目录 $DEST_DIR"
  mkdir -p "$DEST_DIR"
else
  echo "[1/4] 目录已存在: $DEST_DIR"
fi

# 3. 复制文件
echo "[2/4] 安装到 $DEST"
cp "$SRC" "$DEST"
chmod +x "$DEST"

# 4. 检查 PATH
echo "[3/4] 检查 PATH"
NEED_PATH=0
case ":$PATH:" in
  *":$DEST_DIR:"*) echo "      ~/bin 已在 PATH 中" ;;
  *)
    NEED_PATH=1
    echo "      ~/bin 不在 PATH 中，将尝试加入"
    ;;
esac

if [ "$NEED_PATH" = 1 ]; then
  for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
    [ -f "$rc" ] || continue
    if grep -qE '^export PATH="\$HOME/bin:' "$rc" 2>/dev/null; then
      echo "      $rc 已有配置，跳过"
    else
      printf '\n# ===== yunzit =====\nexport PATH="$HOME/bin:$PATH"\n' >> "$rc"
      echo "      已追加到 $rc"
    fi
  done
  echo "      请执行: source ~/.zshrc  (或重开终端)"
fi

# 5. 验证
echo "[4/4] 验证"
if "$DEST" --version >/dev/null 2>&1; then
  echo "      安装成功: $("$DEST" --version)"
else
  echo "[error] 验证失败" >&2
  exit 1
fi

echo "----------------------------------------"
echo "完成。重新打开终端后可直接使用: yunzit help"
