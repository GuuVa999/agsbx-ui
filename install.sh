#!/usr/bin/env bash
# 一键安装 agsbx-ui 交互壳到 /usr/local/bin/agsbx-ui
# 用法：bash install.sh    （root 可装到 /usr/local/bin；非 root 装到 ~/bin）
set -euo pipefail

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$SRC_DIR/agsbx-ui.sh"
[ -f "$SRC" ] || { echo "找不到 $SRC"; exit 1; }

if [ "$(id -u)" -eq 0 ]; then
  BIN_DIR="/usr/local/bin"
else
  BIN_DIR="$HOME/bin"
  mkdir -p "$BIN_DIR"
  grep -q 'export PATH="\$HOME/bin:\$PATH"' "$HOME/.bashrc" 2>/dev/null || \
    echo 'export PATH="$HOME/bin:$PATH"' >> "$HOME/.bashrc"
fi

install -m 755 "$SRC" "$BIN_DIR/agsbx-ui"
echo "已安装：$BIN_DIR/agsbx-ui"
echo "现在可以直接运行： agsbx-ui"
echo "（首次运行会自动拉取上游 argosbx.sh 到 ~/.agsbx-ui/cache/）"
