#!/usr/bin/env bash
set -euo pipefail
SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
for f in agsbx-ui.sh nodecheck.py; do [ -s "$SRC_DIR/$f" ] || { echo "缺少文件：$SRC_DIR/$f" >&2; exit 1; }; done
if [ "$(id -u)" -eq 0 ]; then BIN_DIR=/usr/local/bin; else BIN_DIR="$HOME/bin"; mkdir -p "$BIN_DIR"; grep -q 'export PATH="\$HOME/bin:\$PATH"' "$HOME/.bashrc" 2>/dev/null || echo 'export PATH="$HOME/bin:$PATH"' >> "$HOME/.bashrc"; fi
install -m 755 "$SRC_DIR/agsbx-ui.sh" "$BIN_DIR/agsbx-ui"
install -m 644 "$SRC_DIR/nodecheck.py" "$BIN_DIR/agsbx-ui-nodecheck.py"
echo "已安装：$BIN_DIR/agsbx-ui（诊断模块：$BIN_DIR/agsbx-ui-nodecheck.py）"
