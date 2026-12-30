#!/usr/bin/env bash
# bash install.sh [--run]；远程执行时自动下载菜单脚本。
set -euo pipefail
case ${1:-} in ''|--run) ;; *) echo '用法：bash install.sh [--run]' >&2; exit 2 ;; esac
url=https://raw.githubusercontent.com/GuuVa999/agsbx-ui/main/agsbx-ui.sh
if (( EUID == 0 )); then dir=/usr/local/bin; else dir=$HOME/bin; fi
mkdir -p "$dir"
dest=$dir/sbx
[[ ! -d $dest ]] || { echo "目标是目录：$dest" >&2; exit 1; }
tmp=$(mktemp "$dir/.sbx.XXXXXX")
trap 'rm -f "$tmp"' EXIT
src=''
if [[ -f $0 && ${0##*/} == install.sh ]]; then
  src=$(cd "$(dirname "$0")" && pwd)/agsbx-ui.sh
fi
if [[ -n $src && -f $src ]]; then
  cat "$src" > "$tmp"
elif command -v curl >/dev/null 2>&1; then
  curl -fsSL --connect-timeout 10 --max-time 90 "$url" -o "$tmp"
elif command -v wget >/dev/null 2>&1; then
  wget -qO "$tmp" "$url"
else
  echo '需要 curl 或 wget' >&2; exit 1
fi
grep -q '^#!/.*bash' "$tmp" && grep -q '^main "\$@"' "$tmp" && bash -n "$tmp" || {
  echo '菜单脚本检查失败，未替换现有版本。' >&2; exit 1
}
chmod 755 "$tmp"
mv -f "$tmp" "$dest"
trap - EXIT
printf '安装完成，再次打开请运行：%s\n' "$dest"
# 旧命令 agsbx-ui 已被 sbx 取代；只清理本仓库安装的旧文件。
old=$dir/agsbx-ui
if [[ -f $old && ! -L $old ]] && grep -q '交互式菜单壳' "$old" 2>/dev/null; then
  rm -f "$old" 2>/dev/null && printf '已移除旧命令：%s\n' "$old"
fi
if [[ ${1:-} == --run ]]; then exec "$dest"; fi
