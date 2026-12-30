#!/usr/bin/env bash
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)" || exit 1
cd "$SCRIPT_DIR" || exit 1
export HOME=$(mktemp -d) || exit 1
export AGSBX_UI_DIR=$HOME/ui
mkdir -p "$HOME/ui/cache" "$HOME/bin"
printf '#!/bin/bash\nexit 1\n' > "$HOME/bin/curl"
chmod +x "$HOME/bin/curl"
export PATH=$HOME/bin:$PATH
u=$HOME/ui/cache/argosbx.sh
printf '#!/bin/bash\nexit 0\n' > "$u"
run(){ printf '%b' "$1" | timeout 8 bash agsbx-ui.sh > "$HOME/log" 2>&1 || { tail "$HOME/log"; exit 1; }; }
run '3\ny\n\n0\n'
set -e
grep 'bash .* list$' "$HOME/ui/last.cmd"
run '4\nn\n\n0\n'
grep '已取消' "$HOME/log"; grep ' list$' "$HOME/ui/last.cmd"
run '1\n1\n\n70000\nq\n\n0\n'; grep '端口无效' "$HOME/log"; test ! -e "$HOME/ui/last.env"
printf 'vlpt=443\nuuid=sample123\n' > "$HOME/ui/last.env"
run '2\nn\ny\n\n0\n'; grep ' rep$' "$HOME/ui/last.cmd"; grep -F 'uuid=\"[隐藏]\"' "$HOME/ui/last.cmd"; ! grep -q sample123 "$HOME/ui/last.cmd" || exit 1
cp "$HOME/ui/last.env" "$HOME/orig"; cp "$HOME/ui/last.cmd" "$HOME/history"
printf '#!/bin/bash\nexit 9\n' > "$u"
run '2\nn\ny\n\n0\n'; grep '错误码 9' "$HOME/log"; cmp "$HOME/orig" "$HOME/ui/last.env"; cmp "$HOME/history" "$HOME/ui/last.cmd"
run '0\n'; grep -q '10  全量 HTTPS 连通性测试' "$HOME/log"; echo PASS
