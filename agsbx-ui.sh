#!/usr/bin/env bash
# =====================================================================
#  agsbx-ui.sh —— argosbx 交互式菜单壳（薄封装，不复制上游逻辑）
#
#  上游: https://github.com/yonggekkk/argosbx （无交互脚本 argosbx.sh）
#  用法: bash agsbx-ui.sh            交互菜单
#        bash agsbx-ui.sh --help
#
#  设计要点
#   1) 本壳只做「提问 + 组装上游要求的环境变量 + 调用上游」，不复制任何上游
#      业务逻辑；上游新增协议/变量时只需改本文档顶部的 PROTO_VARS / GLOBAL_ORDER。
#   2) 上游脚本每次运行都从 GitHub Raw 拉取（等价官方一行命令），缓存到
#      ~/.agsbx-ui/cache/argosbx.sh，断网走缓存兜底 → 自动跟随上游更新。
#   3) 变量用环境变量传给上游（env），不经过 shell 二次解析；本次命令行写入
#      ~/.agsbx-ui/last.cmd 与 ~/agsbx-ui.last，方便复现/排错。
#   4) 只依赖 bash + coreutils/awk/sed；键值表用临时文件（不用 bash 关联数组），
#      兼容 bash 3/4/5，也能在 Alpine(ash 除外) 等环境运行。
# =====================================================================
set -uo pipefail

# ---- 颜色（无 TTY 自动关闭，日志清爽）
if [ -t 1 ]; then
  C_B='\033[1;36m'; C_C='\033[1;36m'; C_G='\033[1;32m'; C_Y='\033[1;33m'; C_RD='\033[1;31m'; C_D='\033[2m'; C_R='\033[0m'
else
  C_B=''; C_C=''; C_G=''; C_Y=''; C_RD=''; C_D=''; C_R=''
fi

AGSBX_REPO="yonggekkk/argosbx"
AGSBX_RAW="https://raw.githubusercontent.com/${AGSBX_REPO}/main/argosbx.sh"
AGSBX_UI_DIR="${AGSBX_UI_DIR:-$HOME/.agsbx-ui}"
AGSBX_CACHE="$AGSBX_UI_DIR/cache/argosbx.sh"
STATE_FILE="$AGSBX_UI_DIR/last.env"

# 协议变量（存在即启用；值为端口，空=随机）——顺序同上游 index.html
PROTO_VARS="vlpt xhpt vxpt vwpt xupt xcpt vmpt hypt tupt anpt snpt nvpt arpt sspt sopt"
# 全局/开关变量 —— 顺序同上游 index.html 的 toBashVars
GLOBAL_ORDER="agqc sub subid subpt uuid reym cdnym argo agn agk warp name oap cfip alns hyjpt ippz"

# ---------------------------------------------------------------- 输出
say()  { printf '%b\n' "$*"; }
line() { printf '%b\n' "${C_D}------------------------------------------------------------${C_R}"; }
note() { printf '%b[!] %s%b\n' "$C_Y" "$*" "$C_R"; }
ok()   { printf '%b[OK] %s%b\n' "$C_G" "$*" "$C_R"; }
err()  { printf '%b[x] %s%b\n' "$C_RD" "$*" "$C_R"; }

# ================================================================ 键值表
KV_FILE="$(mktemp "${TMPDIR:-/tmp}/agsbx-kv.XXXXXX")" || exit 1
trap 'rm -f "$KV_FILE" "$KV_FILE.tmp"' EXIT

kv_clear() { : > "$KV_FILE"; }
kv_has()   { grep -q "^$1=" "$KV_FILE" 2>/dev/null; }
kv_get()   { sed -n "s/^$1=//p" "$KV_FILE" 2>/dev/null | head -n1; }
kv_set() { # kv_set <k> <v> —— 值可含空格/引号，原样保存
  local k="$1" v="$2"
  grep -v "^$k=" "$KV_FILE" > "$KV_FILE.tmp" 2>/dev/null
  printf '%s=%s\n' "$k" "$v" >> "$KV_FILE.tmp"
  mv -f "$KV_FILE.tmp" "$KV_FILE"
}
kv_del() { grep -v "^$1=" "$KV_FILE" > "$KV_FILE.tmp" 2>/dev/null; mv -f "$KV_FILE.tmp" "$KV_FILE"; }
kv_put() { [ -n "$2" ] && kv_set "$1" "$2"; return 0; }

build_cmd_string() { # 输出 var="val" ... 字符串
  local out="" k v
  for k in $PROTO_VARS; do
    kv_has "$k" || continue
    v="$(kv_get "$k")"
    case "$k" in uuid|agk|subid) v='[隐藏]' ;; esac
    out+="${k}=\"${v//\"/\\\"}\" "
  done
  for k in $GLOBAL_ORDER; do
    kv_has "$k" || continue
    v="$(kv_get "$k")"
    case "$k" in uuid|agk|subid) v='[隐藏]' ;; esac
    out+="${k}=\"${v//\"/\\\"}\" "
  done
  printf '%s' "${out% }"
}

# ================================================================ 提问
# 统一约定：ask 只负责“问 + 读”，结果放到全局变量 ASK_VALUE（不是 stdout！），
# 因此调用方可以写 ask "..." 默认值，避免 $(...) 带来的各种坑。
ASK_VALUE=""
ASK_EOF=0
ask() {
  local p="$1" d="${2:-}" v
  if [ -n "$d" ]; then printf '%b%s [默认:%s]: %b' "$C_B" "$p" "$d" "$C_R" >&2
  else printf '%b%s: %b' "$C_B" "$p" "$C_R" >&2; fi
  if ! IFS= read -r v; then ASK_VALUE="$d"; ASK_EOF=1; return 0; fi
  ASK_EOF=0
  [ -z "$v" ] && v="$d"
  ASK_VALUE="$v"
  return 0
}
# yes/no：返回 0=yes；提示写 stderr
ask_yes() {
  local v
  printf '%b%s [y/N]: %b' "$C_B" "$1" "$C_R" >&2
  IFS= read -r v
  case "$v" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# ================================================================ 上游获取
fetch_upstream() {
  local out="$1" tmp
  tmp="$(mktemp "${TMPDIR:-/tmp}/agsbx-src.XXXXXX")" || return 1
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --connect-timeout 10 --max-time 90 "$AGSBX_RAW" -o "$tmp" 2>/dev/null
  elif command -v wget >/dev/null 2>&1; then
    wget -q --timeout=15 -O "$tmp" "$AGSBX_RAW" 2>/dev/null
  fi
  if [ -s "$tmp" ] && head -n 1 "$tmp" | grep -q '^#!'; then
    mv -f "$tmp" "$out"; chmod +x "$out" 2>/dev/null; return 0
  fi
  rm -f "$tmp"; return 1
}
resolve_upstream() {
  mkdir -p "$AGSBX_UI_DIR/cache" 2>/dev/null
  fetch_upstream "$AGSBX_CACHE" && return 0
  [ -s "$AGSBX_CACHE" ] && { note "无法联网，改用本地缓存（可能非最新）"; return 0; }
  err "无法获取上游脚本，请检查网络：$AGSBX_RAW"; return 1
}
upstream_version() {
  local f="${1:-$AGSBX_CACHE}" v
  [ -s "$f" ] || { echo 未知; return; }
  v="$(sed -n 's/.*当前版本[：:][[:space:]]*\(V[0-9A-Za-z._-]*\).*/\1/p' "$f" | head -n1 | tr -d '"\r')"
  [ -n "$v" ] && echo "$v" || echo 未知
}
is_installed() {
  [ -d "$HOME/agsbx" ] && { [ -f "$HOME/agsbx/sh.txt" ] || [ -x "$HOME/agsbx/xray" ] || [ -x "$HOME/agsbx/sing-box" ]; } && return 0
  pgrep -f 'agsbx/(s|x)' >/dev/null 2>&1 && return 0
  return 1
}
write_private() {
  local tmp
  tmp=$(mktemp "$1.XXXXXX") || return 1
  if cat > "$tmp" && mv -fT "$tmp" "$1"; then return 0; fi
  rm -f "$tmp"; return 1
}
save_state() { write_private "$STATE_FILE" < "$KV_FILE" || err '配置保存失败，请检查目录权限'; }
load_state() { [ -s "$STATE_FILE" ] && cp -f "$STATE_FILE" "$KV_FILE"; }

# ================================================================ 执行
run_upstream() { # run_upstream [子命令]
  local f="$AGSBX_CACHE" cmdstr k v
  resolve_upstream || return 1
  cmdstr="$(build_cmd_string)"

  say ""
  line
  local nvar; nvar="$(grep -c . "$KV_FILE" 2>/dev/null)"; [ -z "$nvar" ] && nvar=0
  say "${C_B}即将执行（${nvar} 个变量）：${C_R}"
  printf -v cmdstr '%sbash %q' "$cmdstr" "$f"
  if (( $# )); then cmdstr+=" $*"; fi
  printf '  %s\n' "$cmdstr"
  line
  ask_yes "确认执行？" || { note "已取消"; return 1; }

  local -a envs=()
  while IFS='=' read -r k v; do
    [ -n "$k" ] && envs+=("$k=$v")
  done < "$KV_FILE"
  if [ "${#envs[@]}" -gt 0 ]; then
    ( cd "$HOME" && env "${envs[@]}" bash "$f" "$@" )
  else
    ( cd "$HOME" && bash "$f" "$@" )
  fi
  local rc=$?
  if (( rc )); then err "上游返回错误码 $rc，未更新历史和配置"; return "$rc"; fi
  local dest
  for dest in "$AGSBX_UI_DIR/last.cmd" "$HOME/agsbx-ui.last"; do
    write_private "$dest" <<< "$cmdstr" || err "无法保存历史：$dest"
  done
  ok '上游执行完成'
  return 0
}

# ================================================================ 显示
show_selection() {
  local k any=0 v
  say "${C_D}本次已选：${C_R}"
  for k in $PROTO_VARS; do
    kv_has "$k" || continue
    v="$(kv_get "$k")"
    if [ -n "$v" ]; then printf "  • %s  |  端口：%s\n" "$(proto_desc "$k")" "$v"; else printf '  %-5s = (随机端口)\n' "$k"; fi
    any=1
  done
  [ "$any" -eq 0 ] && say "  ${C_Y}（尚未选择协议）${C_R}"
  for k in $GLOBAL_ORDER; do
    v="$(kv_get "$k")"
    if kv_has "$k" && [ -n "$v" ]; then printf '  %-6s = %s\n' "$k" "$v"; fi
  done
}

proto_desc() {
  case "$1" in
    vlpt) echo "Vless-tcp-reality-enc    (Xray)" ;;
    xhpt) echo "Vless-xhttp-reality-enc  (Xray)" ;;
    vxpt) echo "Vless-xhttp-enc          (Xray, Argo 固定隧道)" ;;
    vwpt) echo "Vless-ws-enc             (Xray, 可用于 Argo)" ;;
    xupt) echo "Vless-xhttp-tls-UDP      (Xray)" ;;
    xcpt) echo "Vless-xhttp-tls-TCP/UDP  (Xray, 443 系+域名证书)" ;;
    vmpt) echo "Vmess-ws                 (Sing-box, 可用于 Argo)" ;;
    hypt) echo "Hysteria2                (Sing-box)" ;;
    tupt) echo "Tuic                     (Sing-box)" ;;
    anpt) echo "AnyTLS                   (Sing-box)" ;;
    snpt) echo "Snell-v6                 (Sing-box)" ;;
    nvpt) echo "Naiveproxy               (Sing-box, 需先开启 alns)" ;;
    arpt) echo "Any-reality              (Sing-box)" ;;
    sspt) echo "Shadowsocks-2022         (Sing-box)" ;;
    sopt) echo "Socks5                   (Sing-box)" ;;
  esac
}

# ================================================================ 提问流程
ask_port() { # ask_port <变量> <提示>；空=随机
  local k="$1" p="$2" v
  while :; do
    ask "$p（1–65535，回车随机，q 取消）" ''
    v=$ASK_VALUE
    [[ $ASK_EOF == 1 || $v == q ]] && return 1
    if [[ -z $v || ( $v =~ ^[1-9][0-9]{0,4}$ && $v -le 65535 ) ]]; then
      kv_set "$k" "$v"; return $?
    fi
    err '端口无效，请重新输入'
  done
}

menu_protocols() {
  local i=1 k sel idx key n=0 list=""
  for k in $PROTO_VARS; do list="$list $k"; n=$((n+1)); done
  say ""
  say "${C_B}== 选择协议（编号可多选，空格分隔；回车结束，q 返回）==${C_R}"
  for k in $PROTO_VARS; do
    printf '  %2d) %-5s %s\n' "$i" "$k" "$(proto_desc "$k")"
    i=$((i+1))
  done
  while :; do
    ask "协议编号（例如 1 3）" ""
    [ "$ASK_EOF" = 1 ] && return 1
    sel="$ASK_VALUE"
    [ -z "$sel" ] && break
    [ "$sel" = "q" ] && return 1
    for idx in $sel; do
      if printf '%s' "$idx" | grep -Eq '^[0-9]+$' && [ "$idx" -ge 1 ] && [ "$idx" -le "$n" ]; then
        key="$(printf '%s' "$list" | awk -v n="$idx" '{print $n}')"
        kv_set "$key" ""
        ok "已启用 $key - $(proto_desc "$key")"
      else
        err "无效编号: $idx"
      fi
    done
  done
  say ""
  say "${C_B}== 端口（回车=随机）==${C_R}"
  for k in $PROTO_VARS; do
    kv_has "$k" || continue
    ask_port "$k" "$(proto_desc "$k")" || return 1
  done
}

menu_global() {
  local v
  say ""
  say "${C_B}== 全局配置（回车=跳过，使用上游默认）==${C_R}"

  ask "UUID 密码（留空=随机生成）" "$(kv_get uuid)"
  kv_put uuid "$ASK_VALUE"

  if kv_has vlpt || kv_has xhpt || kv_has arpt; then
    ask "Reality 域名（留空=apple.com）" "$(kv_get reym)"
    kv_put reym "$ASK_VALUE"
  fi

  if ask_yes "启用域名/IP证书 TLS（alns）？"; then
    kv_set alns y
    if ! kv_has nvpt; then
      if ask_yes "顺带启用 Naiveproxy (nvpt)？"; then ask_port nvpt "nvpt 端口"; fi
    fi
  fi

  if kv_has vmpt || kv_has vxpt || kv_has vwpt || kv_has xcpt; then
    ask "CDN 优选IP域名（最多2个，空格分隔；留空=默认）" "$(kv_get cfip)"
    kv_put cfip "$ASK_VALUE"
    ask "CF 解析IP的域名 cdnym（回源/80端口CDN用；留空=默认）" "$(kv_get cdnym)"
    kv_put cdnym "$ASK_VALUE"
  fi

  if kv_has hypt; then
    ask "Hysteria2 端口跳跃（如 123:456 789；留空=不用）" "$(kv_get hyjpt)"
    kv_put hyjpt "$ASK_VALUE"
  fi

  if ask_yes "套 WARP 出站（warp，15 种组合）？"; then
    say "  可用值：s s4 s6 x x4 x6 s4x4 s4x6 s6x4 s6x6 sx4 sx6 s4x s6x sx"
    ask "  输入 warp 值（留空=不用）" "$(kv_get warp)"
    case "$ASK_VALUE" in
      ""|s|s4|s6|x|x4|x6|s4x4|s4x6|s6x4|s6x6|sx4|sx6|s4x|s6x|sx) kv_put warp "$ASK_VALUE" ;;
      *) err "warp 值不合法，已忽略" ;;
    esac
  fi

  ask "节点名称前缀 name（留空=默认协议名）" "$(kv_get name)"
  kv_put name "$ASK_VALUE"

  ask "IPv4/IPv6 配置导出 ippz（4 或 6；留空=自动）" "$(kv_get ippz)"
  case "$ASK_VALUE" in 4|6) kv_set ippz "$ASK_VALUE" ;; "") ;; *) err "ippz 只能是 4 或 6，已忽略" ;; esac

  if ask_yes "开放系统所有端口（oap，执行一次即可关闭）？"; then kv_set oap y; fi

  if ask_yes "启用本地订阅链接（sub）？"; then
    kv_set sub y
    ask "  订阅链接密码 subid（留空=uuid）" "$(kv_get subid)"
    kv_put subid "$ASK_VALUE"
    ask "  订阅链接端口 subpt（留空=随机）" "$(kv_get subpt)"
    kv_put subpt "$ASK_VALUE"
  fi

  if ask_yes "启用 Argo 隧道（argo）？"; then
    say "  主协议可选：vmpt(Vmess-ws) / vwpt(Vless-ws-enc) / vxpt(Vless-xhttp-enc，仅固定隧道)"
    ask "  输入 argo 主协议" "$(kv_get argo)"
    case "$ASK_VALUE" in
      vmpt|vwpt|vxpt)
        kv_set argo "$ASK_VALUE"
        kv_set "$ASK_VALUE" ""
        if ask_yes "  使用 UDP 模式（agqc=y）？"; then kv_set agqc y; fi
        ask "  Argo 固定隧道域名 agn（留空=临时隧道）" "$(kv_get agn)"
        if [ -n "$ASK_VALUE" ]; then
          kv_set agn "$ASK_VALUE"
          ask "  Argo 固定隧道 Token agk（必填）" "$(kv_get agk)"
          if [ -z "$ASK_VALUE" ]; then err "固定隧道必须填 Token，已忽略固定隧道"; kv_del agn; kv_del agk
          else kv_set agk "$ASK_VALUE"; fi
        else
          kv_del agn; kv_del agk
        fi
        ;;
      "") note "未填 argo 主协议，跳过" ;;
      *) err "argo 只能是 vmpt/vwpt/vxpt，已忽略" ;;
    esac
  fi
  return 0
}

has_any_proto() { local k; for k in $PROTO_VARS; do kv_has "$k" && return 0; done; return 1; }

menu_install() {
  kv_clear
  menu_protocols || { note "已取消配置"; return; }
  has_any_proto || { err "未选择任何协议，返回主菜单"; return; }
  menu_global
  say ""
  show_selection
  run_upstream && save_state
}

menu_rep() {
  load_state || { err "没有上次配置，请先执行安装"; return; }
  say ""
  say "${C_B}== 复用上次配置（$STATE_FILE）==${C_R}"
  show_selection
  if ask_yes "修改配置后再执行？"; then
    menu_protocols || { note "已取消配置"; return; }
    menu_global
    show_selection
  fi
  has_any_proto || { err "未选择任何协议"; return; }
  run_upstream rep && save_state
}

menu_shortcut() { kv_clear; run_upstream "$1" || true; }

menu_del() {
  err "即将卸载 argosbx（删除 ~/agsbx、服务、crontab、快捷命令）"
  ask_yes "确认卸载？" || { note "已取消"; return; }
  kv_clear
  run_upstream del || true
}

menu_status() {
  resolve_upstream || true
  say ""
  say "${C_B}== 上游 ==${C_R}"
  say "  地址：$AGSBX_RAW"
  say "  版本：$(upstream_version "$AGSBX_CACHE")"
  say "  缓存：$AGSBX_CACHE（$(date -r "$AGSBX_CACHE" '+%F %T' 2>/dev/null || echo 无)）"
  say ""
  say "${C_B}== 安装状态 ==${C_R}"
  if is_installed; then
    say "  已安装：$HOME/agsbx"
    [ -s "$HOME/agsbx/sh.txt" ] && say "  上次命令: $(cat "$HOME/agsbx/sh.txt")"
    [ -s "$AGSBX_UI_DIR/last.cmd" ] && { say "  本壳上次命令:"; sed 's/^/    /' "$AGSBX_UI_DIR/last.cmd"; }
  else
    say "  未检测到安装"
  fi
  say ""
  say "${C_B}== 内核 ==${C_R}"
  pgrep -f 'agsbx/s' >/dev/null 2>&1 && say "  ● Sing-box 运行中" || say "  ○ Sing-box 未运行"
  pgrep -f 'agsbx/x' >/dev/null 2>&1 && say "  ● Xray 运行中" || say "  ○ Xray 未运行"
  pgrep -f 'agsbx/c' >/dev/null 2>&1 && say "  ● Cloudflared(Argo) 运行中" || say "  ○ Cloudflared 未运行"
  say ""
  say "${C_B}== 等价快捷命令 ==${C_R}"
  say "  agsbx list / res / upx / ups / upa / del"
}

install_core() (
  local arch name=$1 hash tmp dir="$HOME/agsbx"
  case $(uname -m) in x86_64|amd64) arch=amd64;; arm64|aarch64) arch=arm64;; *) err '不支持此架构'; return 1;; esac
  case $name-$arch in
    sing-box-amd64) hash=e65b2468a3da341e2e12f0497014d3ce8456d512483f512f4e629721e61ebe0c;;
    sing-box-arm64) hash=25f3bfbd90da712229163f835ad8e786cf530453e6ea63bbeba838fd1a0cd586;;
    xray-amd64) hash=1c5640ac2686869b34620ced0677c46482279bd371fb290dc4bade4a5fec7fcd;;
    xray-arm64) hash=8c93d7893cbd54510232fa30c3e0a53282b1b531bc949f077976f86ee473bd42;;
    *) return 1;;
  esac
  mkdir -p "$dir" || return 1
  if [[ -e $dir/$name || -L $dir/$name ]]; then note "$name 已存在，跳过"; return 0; fi
  tmp=$(mktemp "$dir/.download.XXXXXX") || return 1
  trap 'rm -f "$tmp"' EXIT
  curl -fsSL --max-time 120 --retry 1 "https://github.com/$AGSBX_REPO/releases/download/argosbx/$name-$arch" -o "$tmp" || { err "$name 下载失败"; return 1; }
  [[ $(sha256sum < "$tmp" | cut -d' ' -f1) == "$hash" ]] || { err '校验失败，请核对上游版本'; return 1; }
  chmod 755 "$tmp" && "$tmp" version && ln -T "$tmp" "$dir/$name" || { err "$name 安装失败"; return 1; }
  ok "$name 已安装，未启动服务"
)
menu_core() {
  say '  1  Xray    2  Sing-box    3  两者都装    0  返回'
  ask '选择内核（仅安装，不启动）' ''
  case $ASK_VALUE in
    1) install_core xray;; 2) install_core sing-box;;
    3) install_core xray; install_core sing-box;;
    0|'') return;; *) err '无效选择';;
  esac
}

menu_health() {
  if ! command -v python3 >/dev/null 2>&1 || ! command -v ss >/dev/null 2>&1; then
    err '缺少 python3 或 ss（iproute2），无法检查'; return 2
  fi
  local base
  base="$(cd "$(dirname "$0")" && pwd)"
  if [ ! -f "$base/nodecheck.py" ]; then base="$(dirname "$(command -v agsbx-ui)")"; fi
  python3 "$base/nodecheck.py" health
}
menu_node_test() {
  if [ "$(id -u)" -eq 0 ]; then
    err '节点测试会建立本机临时出站连接和客户端进程；为降低风险，请用非 root 账号运行，或在临时副本中执行'; return 2
  fi
  if ! command -v python3 >/dev/null 2>&1 || ! command -v ss >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
    err '缺少 python3、ss 或 curl；节点测试无法运行'; return 2
  fi
  local base
  base="$(cd "$(dirname "$0")" && pwd)"
  if [ ! -f "$base/nodecheck.py" ]; then base="$(dirname "$(command -v agsbx-ui)")"; fi
  python3 "$base/nodecheck.py" test
}

banner() {
  local state='未检测到安装' cfg='暂无'
  is_installed && state='已检测到安装'
  [ -s "$STATE_FILE" ] && cfg='可复用'
  line
  say "${C_B}  AGSBX UI   /   管理面板${C_R}"
  say "  $state    上游 $(upstream_version)"
  say "  本地配置：$cfg"
  line
}

usage() {
  cat <<'EOF'
agsbx-ui.sh —— argosbx 交互式菜单壳

用法：
  bash agsbx-ui.sh               打开交互菜单
  bash agsbx-ui.sh --version     显示本壳与上游版本
  bash agsbx-ui.sh --update      强制刷新上游缓存
  bash agsbx-ui.sh --help        本帮助

环境变量：
  AGSBX_UI_DIR   缓存/状态目录（默认 ~/.agsbx-ui）

说明：本壳只提问并组装环境变量，实际执行由上游 argosbx.sh 完成。
EOF
}

main() {
  case "${1:-}" in
    --help|-h) usage; exit 0 ;;
    --version|-v)
      resolve_upstream >/dev/null 2>&1 || true
      echo "agsbx-ui 版本：V2.1.0"
      echo "上游 argosbx 版本：$(upstream_version "$AGSBX_CACHE")"
      echo "上游地址：$AGSBX_RAW"
      exit 0 ;;
    --update)
      resolve_upstream || exit 1
      echo "上游已刷新：$(upstream_version "$AGSBX_CACHE")"
      echo "缓存：$AGSBX_CACHE"
      exit 0 ;;
  esac

  resolve_upstream || true
  while :; do
    banner
    say "${C_C}  配置与节点${C_R}"
    say '  1  新建配置 / 重新安装'
    say '  2  复用上次配置重建'
    say '  3  查看节点信息'
    say "\n${C_C}  服务维护${C_R}"
    say '  8  安装内核（不启动）'
    say '  4  重启服务'
    say '  5  更新内核'
    say '  9  节点健康检查'
    say ' 10  全量 HTTPS 连通性测试'
    say '  7  查看运行状态与版本'
    line
    say "  ${C_RD}6  卸载服务${C_R}       0  退出"
    ask "请输入数字" ""
    [ "$ASK_EOF" = 1 ] && { say ""; say "输入结束，退出。"; break; }
    case "$ASK_VALUE" in
      1) menu_install ;;
      2) menu_rep ;;
      3) menu_shortcut list ;;
      8) menu_core ;;
      9) menu_health ;;
      10) menu_node_test ;;
      4) menu_shortcut res ;;
      5)
        ask "选择内核 x=upx(ray) / s=ups(sing-box) / a=upa(argo)" ""
        case "$ASK_VALUE" in
          x|X|upx) menu_shortcut upx ;;
          s|S|ups) menu_shortcut ups ;;
          a|A|upa) menu_shortcut upa ;;
          "") ;;
          *) err "无效选择：$ASK_VALUE" ;;
        esac ;;
      6) menu_del ;;
      7) menu_status ;;
      0) say "再见"; break ;;
      "") ;;
      *) err "无效输入：$ASK_VALUE" ;;
    esac
    say ""
    ask "按回车返回主菜单" ""
  done
}

main "$@"
