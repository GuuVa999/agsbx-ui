#!/usr/bin/env bash
# bash install.sh [--run]；远程执行时自动下载菜单脚本。
set -euo pipefail
case ${1:-} in ''|--run) ;; *) echo '用法：bash install.sh [--run]' >&2; exit 2 ;; esac
url=https://raw.githubusercontent.com/GuuVa999/agsbx-ui/main/agsbx-ui.sh
if (( EUID == 0 )); then dir=/usr/local/bin; else dir=$HOME/bin; fi
mkdir -p "$dir"
dest=$dir/agsbx-ui
[[ ! -d $dest ]] || { echo "目标是目录：$dest" >&2; exit 1; }
tmp=$(mktemp "$dir/.agsbx-ui.XXXXXX")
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
if [[ ${1:-} == --run ]]; then exec "$dest"; fi
