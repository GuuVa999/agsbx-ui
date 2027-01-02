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

AGSBX_REPO="yonggekkk/argosbx"
AGSBX_RAW="https://raw.githubusercontent.com/${AGSBX_REPO}/main/argosbx.sh"
AGSBX_UI_DIR="${AGSBX_UI_DIR:-$HOME/.agsbx-ui}"
AGSBX_CACHE="$AGSBX_UI_DIR/cache/argosbx.sh"
SOHUA_REPO="ttttwei/Argo-suoha"
SOHUA_RAW="https://raw.githubusercontent.com/${SOHUA_REPO}/main/suoha.sh"
SOHUA_DIR="/opt/suoha"
STATE_FILE="$AGSBX_UI_DIR/last.env"

# 协议变量（存在即启用；值为端口，空=随机）——顺序同上游 index.html
PROTO_VARS="vlpt xhpt vxpt vwpt xupt xcpt vmpt hypt tupt anpt snpt nvpt arpt sspt sopt"
# 全局/开关变量 —— 顺序同上游 index.html 的 toBashVars
GLOBAL_ORDER="agqc sub subid subpt uuid reym cdnym argo agn agk warp name oap cfip alns hyjpt ippz"

# ---------------------------------------------------------------- 输出
if [ -t 1 ]; then
  C_R=$'\033[0m'; C_B=$'\033[1m'; C_G=$'\033[32m'; C_Y=$'\033[33m'
  C_RD=$'\033[31m'; C_C=$'\033[36m'; C_D=$'\033[2m'
else
  C_R=""; C_B=""; C_G=""; C_Y=""; C_RD=""; C_C=""; C_D=""
fi
say()  { printf '%b\n' "$*"; }
line() { printf '%b\n' "${C_D}------------------------------------------------------------${C_R}"; }
note() { printf '%b[!] %s%b\n' "$C_Y" "$*" "$C_R"; }
ok()   { printf '%b[OK] %s%b\n' "$C_G" "$*" "$C_R"; }
err()  { printf '%b[x] %s%b\n' "$C_RD" "$*" "$C_R"; }

# ================================================================ 键值表
KV_FILE="$(mktemp "${TMPDIR:-/tmp}/agsbx-kv.XXXXXX")" || exit 1
trap 'rm -f "$KV_FILE" "$KV_FILE.tmp" "$KV_FILE.bak"' EXIT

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
    v="$(kv_get "$k")"; out+="${k}=\"${v//\"/\\\"}\" "
  done
  for k in $GLOBAL_ORDER; do
    kv_has "$k" || continue
    v="$(kv_get "$k")"; out+="${k}=\"${v//\"/\\\"}\" "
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
  local dir="$HOME/agsbx" exe target
  [[ -f $dir/sh.txt || -f $dir/sb.json || -f $dir/xr.json || -x $dir/xray || -x $dir/sing-box ]] && return 0
  [[ -d $dir ]] || return 1
  for exe in /proc/[0-9]*/exe; do
    target=$(readlink "$exe" 2>/dev/null) || continue
    case "$target" in "$dir/xray"*|"$dir/sing-box"*) return 0 ;; esac
  done
  return 1
}
save_state() { mkdir -p "$AGSBX_UI_DIR" 2>/dev/null; cp -f "$KV_FILE" "$STATE_FILE" 2>/dev/null || true; }
load_state() { [ -s "$STATE_FILE" ] || return 1; cp -f "$STATE_FILE" "$KV_FILE" 2>/dev/null; return 0; }

# ================================================================ 执行
run_upstream() { # run_upstream [子命令]
  local f="$AGSBX_CACHE" cmdstr k v
  resolve_upstream || return 1
  cmdstr="$(build_cmd_string)"
  if [[ ${1:-} == rep ]]; then
    note "将使用 rep 重建配置，服务会短暂中断，未选择的协议将被移除。"
  fi
  line
  printf '%s\n' "${cmdstr:+$cmdstr }bash argosbx.sh${*:+ $*}"
  line
  if [[ $# == 0 || ${1:-} == rep ]]; then save_state; fi
  mkdir -p "$AGSBX_UI_DIR" 2>/dev/null
  { [ -n "$cmdstr" ] && printf '%s\n' "$cmdstr"; [ $# -gt 0 ] && printf '%s\n' "$*"; } > "$AGSBX_UI_DIR/last.cmd" 2>/dev/null
  cp -f "$AGSBX_UI_DIR/last.cmd" "$HOME/agsbx-ui.last" 2>/dev/null || true

  local -a envs=()
  while IFS='=' read -r k v; do
    [ -n "$k" ] && envs+=("$k=$v")
  done < "$KV_FILE"
  (
    cd "$HOME" || exit 1
    if [[ $# == 0 || ${1:-} == rep ]]; then unset argo agqc agn agk; fi
    if [ "${#envs[@]}" -gt 0 ]; then
      env "${envs[@]}" bash "$f" "$@"
    else
      bash "$f" "$@"
    fi
  )
}

# ================================================================ 显示
show_selection() {
  local k any=0 v
  say "${C_D}本次已选：${C_R}"
  for k in $PROTO_VARS; do
    kv_has "$k" || continue
    v="$(kv_get "$k")"
    printf '  %s：%s\n' "$(proto_name "$k")" "${v:-随机端口}"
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
    nvpt) echo "Naiveproxy               (Sing-box, 需先开启证书)" ;;
    arpt) echo "Any-reality              (Sing-box)" ;;
    sspt) echo "Shadowsocks-2022         (Sing-box)" ;;
    sopt) echo "Socks5                   (Sing-box)" ;;
  esac
}

# ================================================================ 提问流程
# 端口提示与协议列表共用名称，不显示内核注释和内部变量名。
proto_name() {
  local desc
  desc=$(proto_desc "$1")
  printf '%s' "${desc%% *}"
}

ask_port() {
  local k="$1" label v
  label=$(proto_name "$k")
  ask "$label 端口（回车=随机端口）" ""
  v="$ASK_VALUE"
  if [ -z "$v" ]; then kv_set "$k" ""; ok "$label 已启用（随机端口）"; return; fi
  if printf '%s' "$v" | grep -Eq '^[0-9]+$' && [ "$v" -ge 1 ] && [ "$v" -le 65535 ]; then
    kv_set "$k" "$v"; ok "$label 已启用（端口 $v）"
  else
    err "$label 端口无效，改为随机端口"; kv_set "$k" ""
  fi
}

# 读取一行协议操作：编号=添加，-编号=移除（如 -2），重复编号自动合并。
# 成功返回 0，变更结果写入 PICK_ADDED / PICK_REMOVED / PICK_CHANGED；0/q/EOF 返回 1。
PICK_ADDED=""
PICK_REMOVED=""
PICK_CHANGED=0
prompt_protocol_ops() {
  local token idx k valid
  local -a names choices
  read -r -a names <<< "$PROTO_VARS"
  while :; do
    ask "协议编号" ""
    [ "$ASK_EOF" = 0 ] || return 1
    read -r -a choices <<< "$ASK_VALUE"
    if (( ${#choices[@]} == 0 )); then
      if has_any_proto; then
        PICK_ADDED=""; PICK_REMOVED=""; PICK_CHANGED=0
        return 0
      fi
      err "请至少选择一个协议，或输入 0 返回。"
      continue
    fi
    if (( ${#choices[@]} == 1 )); then
      case "${choices[0]}" in 0|q|Q) return 1 ;; esac
    fi
    valid=1
    for token in "${choices[@]}"; do
      if [[ $token =~ ^-[1-9][0-9]?$ ]]; then
        idx=${token#-}
      elif [[ $token =~ ^[1-9][0-9]?$ ]]; then
        idx=$token
      else
        valid=0
        break
      fi
      (( idx <= ${#names[@]} )) || { valid=0; break; }
    done
    if (( ! valid )); then
      err "编号应为 1 到 ${#names[@]}（移除请写 -编号，如 -2），请重新输入整行。"
      continue
    fi
    cp -f "$KV_FILE" "$KV_FILE.bak" || return 1
    for token in "${choices[@]}"; do
      if [[ $token == -* ]]; then
        idx=${token#-}; k=${names[$((idx-1))]}
        kv_has "$k" && kv_del "$k"
      else
        k=${names[$((token-1))]}
        kv_has "$k" || kv_set "$k" ""
      fi
    done
    if ! has_any_proto; then
      cp -f "$KV_FILE.bak" "$KV_FILE"
      err "至少需要保留一个协议，已撤销本次修改。"
      continue
    fi
    PICK_ADDED=""; PICK_REMOVED=""; PICK_CHANGED=0
    for k in "${names[@]}"; do
      if kv_has "$k"; then
        if ! grep -q "^$k=" "$KV_FILE.bak"; then
          PICK_ADDED+="$k "; PICK_CHANGED=1
          ok "已添加 $(proto_desc "$k")"
        fi
      elif grep -q "^$k=" "$KV_FILE.bak"; then
        PICK_REMOVED+="$k "; PICK_CHANGED=1
        note "已移除 $(proto_desc "$k")"
      fi
    done
    PICK_ADDED=${PICK_ADDED% }
    PICK_REMOVED=${PICK_REMOVED% }
    return 0
  done
}

menu_protocols() {
  local i=1 k
  local -a names
  read -r -a names <<< "$PROTO_VARS"
  say ""
  say "${C_B}== 选择协议（单选 8，多选 1 4 8；回车进入端口设置，0 返回）==${C_R}"
  for k in "${names[@]}"; do
    printf '  %2d) %s\n' "$i" "$(proto_desc "$k")"
    i=$((i+1))
  done
  if has_any_proto; then note "保留原协议：可追加编号，或用 -编号 移除（如 -2）；直接回车继续。"; fi
  prompt_protocol_ops || return 1
  say ""
  say "${C_B}== 端口（回车=随机）==${C_R}"
  for k in "${names[@]}"; do
    kv_has "$k" || continue
    ask_port "$k"
    [ "$ASK_EOF" = 0 ] || return 1
  done
  return 0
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

  note "可先在主菜单 9 申请证书；若缺少私钥，启用后上游可能调用证书工具。"
  if ask_yes "启用域名/IP证书 TLS（alns）？"; then
    kv_set alns y
    if ! kv_has nvpt; then
      if ask_yes "顺带启用 Naiveproxy？"; then ask_port nvpt; fi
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
  case "$ASK_VALUE" in 4|6) kv_set ippz "$ASK_VALUE" ;; "") ;; *) err "ippz 只能 4 或 6，已忽略" ;; esac

  if ask_yes "开放系统所有端口（oap，执行一次即可关闭）？"; then kv_set oap y; fi

  if ask_yes "启用本地订阅链接（sub）？"; then
    kv_set sub y
    ask "  订阅链接密码 subid（留空=uuid）" "$(kv_get subid)"
    kv_put subid "$ASK_VALUE"
    ask "  订阅链接端口（留空=随机）" "$(kv_get subpt)"
    kv_put subpt "$ASK_VALUE"
  fi

  if ask_yes "启用 Argo 隧道？（直接回车默认关闭）"; then
    say "  主协议可选：vmpt(Vmess-ws) / vwpt(Vless-ws-enc) / vxpt(Vless-xhttp-enc，仅固定隧道)"
    ask "  输入 argo 主协议" "$(kv_get argo)"
    case "$ASK_VALUE" in
      vmpt|vwpt|vxpt)
        kv_set argo "$ASK_VALUE"
        kv_has "$ASK_VALUE" || kv_set "$ASK_VALUE" ""
        if ask_yes "  使用 UDP 模式（agqc=y）？"; then kv_set agqc y; else kv_del agqc; fi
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
      "") note "未填主协议，已关闭 Argo"; clear_argo ;;
      *) err "主协议无效，已关闭 Argo"; clear_argo ;;
    esac
  else
    clear_argo
  fi
  return 0
}

clear_argo() {
  local k
  for k in argo agqc agn agk; do kv_del "$k"; done
}

has_any_proto() { local k; for k in $PROTO_VARS; do kv_has "$k" && return 0; done; return 1; }

show_protocol_list() {
  local i=1 k v
  for k in $PROTO_VARS; do
    if kv_has "$k"; then
      v="$(kv_get "$k")"
      printf '  %2d) [已选] %s（端口：%s）\n' "$i" "$(proto_desc "$k")" "${v:-随机}"
    else
      printf '  %2d) [未选] %s\n' "$i" "$(proto_desc "$k")"
    fi
    i=$((i+1))
  done
}

# 主菜单 2：只改协议集合，保留全局项和未移除协议的端口，随后直接 rep 重建。
menu_edit_protocols() {
  local k mainproto
  load_state || { err "没有上次配置，请先执行 1) 安装或重新配置"; return; }
  has_any_proto || { err "当前配置没有协议，请先执行 1) 安装或重新配置"; return; }
  say ""
  say "${C_B}== 增减协议（保留全局配置；重建后生效）==${C_R}"
  show_protocol_list
  say ""
  note "输入编号添加，输入 -编号 移除（如 -2）；多个用空格分隔；直接回车不修改，0 返回。"
  prompt_protocol_ops || { note "已取消，未修改协议。"; return; }
  if [ "$PICK_CHANGED" != 1 ]; then note "协议未变化，未执行重建。"; return; fi
  for k in $PICK_ADDED; do
    ask_port "$k"
    if [ "$ASK_EOF" != 0 ]; then err "输入结束，已取消修改。"; return; fi
  done
  mainproto="$(kv_get argo)"
  if [ -n "$mainproto" ] && ! kv_has "$mainproto"; then
    clear_argo
    note "Argo 主协议已移除，已同时关闭 Argo 隧道配置。"
  fi
  say ""
  show_selection
  run_upstream rep || true
}

menu_install() {
  kv_clear
  menu_protocols || return 2
  has_any_proto || { err "未选择任何协议，返回主菜单"; return; }
  menu_global
  say ""
  show_selection
  if is_installed; then
    note "检测到已安装 Argosbx，自动追加 rep。"
    run_upstream rep || true
  else
    run_upstream || true
  fi
}

menu_rep() {
  load_state || { err "没有上次配置，请先执行安装"; return; }
  say ""
  say "${C_B}== 复用上次配置（$STATE_FILE）==${C_R}"
  show_selection
  if ask_yes "修改配置后再执行？"; then
    menu_protocols || return 2
    menu_global
    show_selection
  fi
  has_any_proto || { err "未选择任何协议"; return; }
  run_upstream rep || true
}

menu_shortcut() { kv_clear; run_upstream "$1" || true; }

menu_del() {
  err "即将卸载 argosbx（删除 ~/agsbx、服务、crontab、快捷命令）"
  ask_yes "确认卸载？" || { note "已取消"; return; }
  kv_clear
  run_upstream del || true
}

# 只读取证书元数据，不展示私钥，也不把证书工具的输入写入菜单配置。
cert_status() {
  local crt=/root/ygkkkca/cert.crt key=/root/ygkkkca/private.key
  if [[ ! -s $crt || ! -s $key ]]; then
    note "未找到完整的证书和私钥（/root/ygkkkca）。"
    return
  fi
  say "证书和私钥文件已存在。"
  if command -v openssl >/dev/null 2>&1; then
    openssl x509 -in "$crt" -noout -subject -enddate 2>/dev/null || {
      err "无法解析证书，请检查证书文件。"; return
    }
    openssl x509 -in "$crt" -noout -checkend 0 >/dev/null 2>&1 || note "证书可能已过期，请检查。"
  fi
}

open_acme() (
  local url=https://raw.githubusercontent.com/yonggekkk/acme-yg/main/acme.sh tmp
  cd /root || exit 1
  tmp=$(mktemp /root/.agsbx-acme.XXXXXX) || exit 1
  trap 'rm -f "$tmp"' EXIT
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --connect-timeout 10 --max-time 90 "$url" -o "$tmp" || exit 1
  else
    wget -qO "$tmp" "$url" || exit 1
  fi
  grep -q '^#!/.*bash' "$tmp" && grep -q 'ygkkkca' "$tmp" && bash -n "$tmp" || exit 1
  HOME=/root bash "$tmp"
)

menu_cert() {
  (( EUID == 0 )) || { err "证书管理需要 root 权限。"; return; }
  say "${C_B}== 域名与 IP 证书管理 ==${C_R}"
  cert_status
  say "申请、查询、续期或删除证书：yonggekkk/acme-yg"
  note "打开工具可能安装或更新软件包、改写系统 DNS。"
  note "80 端口模式会强制停止占用该端口的进程，可能中断网站。"
  note "重新申请或卸载可能删除已有证书和配置，请先备份。"
  ask_yes "下载并运行官方证书工具？" || return 0
  open_acme || err "证书工具下载、检查或运行失败，请查看上方提示。"
  cert_status
  note "申请后请在安装或重建节点时启用域名/IP 证书。本菜单不会自动重建节点。"
}

# Argo-suoha 是独立项目，不复制其业务逻辑；这里只负责状态提示、确认和调用官方脚本。
suoha_status() {
  local unit svc
  if [[ -d $SOHUA_DIR || -x /usr/bin/suoha ]]; then
    say "已检测到 Argo-suoha：$SOHUA_DIR（管理命令：suoha）"
    [[ -s $SOHUA_DIR/v2ray.txt ]] && say "  节点链接文件：$SOHUA_DIR/v2ray.txt"
  else
    say "未检测到 Argo-suoha 服务模式安装（梭哈模式为临时运行，重启后失效）。"
  fi
  if command -v systemctl >/dev/null 2>&1; then
    for svc in cloudflared xray; do
      unit="/etc/systemd/system/${svc}.service"
      [[ -f $unit ]] || unit="/lib/systemd/system/${svc}.service"
      if [[ -f $unit ]] && grep -q "$SOHUA_DIR" "$unit" 2>/dev/null; then
        if systemctl is-active --quiet "${svc}.service" 2>/dev/null; then
          say "  ● ${svc}.service 运行中"
        else
          say "  ○ ${svc}.service 未运行"
        fi
      fi
    done
  fi
}

open_suoha() (
  local url="$SOHUA_RAW" tmp
  cd /root || exit 1
  tmp=$(mktemp /root/.agsbx-suoha.XXXXXX) || exit 1
  trap 'rm -f "$tmp" "$tmp.clean"' EXIT
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --connect-timeout 10 --max-time 90 "$url" -o "$tmp" || exit 1
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$tmp" "$url" || exit 1
  else
    echo "需要 curl 或 wget" >&2
    exit 1
  fi
  tr -d '\r' < "$tmp" > "$tmp.clean" || exit 1
  grep -q '^#!/.*bash' "$tmp.clean" && grep -q 'suoha' "$tmp.clean" && bash -n "$tmp.clean" || exit 1
  HOME=/root bash "$tmp.clean"
)

menu_suoha() {
  (( EUID == 0 )) || { err "Argo-suoha 需要 root 权限。"; return; }
  say "${C_B}== Argo-suoha 独立隧道（ttttwei/Argo-suoha）==${C_R}"
  suoha_status
  say "这是独立于 Argosbx 的 Cloudflare Tunnel 一键脚本，可创建 VMess/VLESS 节点，无需公网 IP。"
  note "梭哈模式不需要域名，但重启后失效；服务模式需要 Cloudflare 托管域名，重启后保留。"
  note "运行时会下载 Xray、cloudflared，可能安装依赖；服务模式会写入 /opt/suoha、/usr/bin/suoha 和 systemd 单元。"
  note "官方脚本会结束系统中名为 xray/cloudflared-linux 的进程，并写入 /lib/systemd/system/xray.service、cloudflared.service；卸载会删除 ~/.cloudflared。"
  if is_installed; then
    note "检测到已安装 Argosbx：运行 Argo-suoha 可能中断现有 Xray 节点，请先备份并确认。"
  fi
  note "节点链接使用 Cloudflare 边缘的 80/443 端口；VPS 本地 Xray 监听 localhost 随机端口，不占用本地 80。"
  note "本菜单不会自动修改防火墙，也不会自动卸载或重建 Argosbx 节点。"
  ask_yes "下载并运行官方 Argo-suoha 脚本？" || return 0
  open_suoha || err "Argo-suoha 下载、检查或运行失败，请查看上方提示。"
  suoha_status
  note "服务安装后可用命令 suoha 管理；卸载/清理请使用官方菜单，菜单壳不会自动删除。"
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

banner() {
  say ""
  say "${C_B}============================================================${C_R}"
  say "${C_B}  Argosbx 交互式菜单壳：sbx${C_R}"
  say "  上游：https://github.com/${AGSBX_REPO}    上游版本：${C_G}$(upstream_version "$AGSBX_CACHE")${C_R}"
  if is_installed; then say "  状态：${C_G}已安装${C_R}（\$HOME/agsbx）"
  else say "  状态：${C_Y}未检测到安装${C_R}"; fi
  say "${C_B}============================================================${C_R}"
}

usage() {
  cat <<'EOF'
sbx —— argosbx 交互式菜单壳

用法：
  sbx              打开交互菜单
  sbx --version    显示本壳与上游版本
  sbx --update     强制刷新上游缓存
  sbx --help       本帮助

环境变量：
  AGSBX_UI_DIR   缓存/状态目录（默认 ~/.agsbx-ui）

说明：菜单 1-7 调用上游 argosbx.sh（2 增减协议，3 复用配置重建），菜单 8 为状态与版本检查，菜单 9 调用 acme-yg，菜单 10 调用 Argo-suoha。
EOF
}

main() {
  case "${1:-}" in
    --help|-h) usage; exit 0 ;;
    --version|-v)
      resolve_upstream >/dev/null 2>&1 || true
      echo "sbx 版本：V2.3.0"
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
    say ""
    say "  1) ${C_B}安装或重新配置${C_R}"
    say "  2) ${C_B}增减协议${C_R}（在当前配置上添加或移除，然后重建）"
    say "  3) ${C_B}使用上次配置重建${C_R}"
    say "  4) ${C_B}查看节点信息${C_R}"
    say "  5) ${C_B}重启服务${C_R}"
    say "  6) ${C_B}更新内核${C_R}（Xray、Sing-box、Argo）"
    say "  7) ${C_B}卸载脚本和服务${C_R}"
    say "  8) ${C_B}查看运行状态和版本${C_R}"
    say "  9) ${C_B}证书管理${C_R}（申请、查询、续期、删除）"
    say " 10) ${C_B}Argo-suoha 独立隧道${C_R}（VMess/VLESS，无需公网 IP）"
    say "  0) 退出"
    say ""
    ask "请输入数字" ""
    [ "$ASK_EOF" = 1 ] && { say ""; say "输入结束，退出。"; break; }
    case "$ASK_VALUE" in
      1) menu_install; [ $? -eq 2 ] && continue ;;
      2) menu_edit_protocols ;;
      3) menu_rep; [ $? -eq 2 ] && continue ;;
      4) menu_shortcut list ;;
      5) menu_shortcut res ;;
      6)
        ask "选择内核 x=upx(ray) / s=ups(sing-box) / a=upa(argo)" ""
        case "$ASK_VALUE" in
          x|X|upx) menu_shortcut upx ;;
          s|S|ups) menu_shortcut ups ;;
          a|A|upa) menu_shortcut upa ;;
          "") ;;
          *) err "无效选择：$ASK_VALUE" ;;
        esac ;;
      7) menu_del ;;
      8) menu_status ;;
      9) menu_cert ;;
      10) menu_suoha ;;
      0) say "再见"; break ;;
      "") ;;
      *) err "无效输入：$ASK_VALUE" ;;
    esac
    say ""
    ask "按回车返回主菜单" ""
  done
}

main "$@"
