## VPS 一键安装并进入菜单

需要 Bash 和 curl。在 SSH 终端执行：

```bash
bash -c 's=$(curl -fsSL https://raw.githubusercontent.com/GuuVa999/agsbx-ui/main/install.sh) && bash -c "$s" agsbx-install --run'
```

root 安装到 `/usr/local/bin/agsbx-ui`，普通用户安装到 `~/bin/agsbx-ui`。涉及防火墙、系统服务等操作通常需要 root。菜单会联网获取上游脚本；安装菜单不等于部署服务。
