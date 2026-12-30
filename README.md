# agsbx-ui —— argosbx 交互式菜单壳

给 [yonggekkk/argosbx](https://github.com/yonggekkk/argosbx) 这个**无交互**（全用环境变量传参）的
代理部署脚本加一个在 VPS 里直接用的**交互菜单**，同时**不复制上游逻辑**、**自动跟随上游更新**。

```
agsbx-ui.sh      主程序（薄封装：只提问 + 组装变量 + 调上游）
install.sh       一键装到 /usr/local/bin/agsbx-ui
```

## 1. 为什么这样设计（跟随更新）

上游 `argosbx.sh` 的接口是「**一堆环境变量 + 一个子命令**」：

```bash
vlpt="443" vmpt="8443" warp="s4" uuid="xxx" sub="y" \
  bash <(curl -Ls https://raw.githubusercontent.com/yonggekkk/argosbx/main/argosbx.sh)
```

因此交互壳只需要做三件事：

1. 询问用户启用哪些协议/端口/全局变量；
2. 组装为 `KEY=value` 环境变量；
3. 调用上游脚本并等待其完成。

上游每次执行前自动从 GitHub Raw 拉取最新脚本，失败时回退到缓存。

## 2. 快速开始

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/GuuVa999/agsbx-ui/main/agsbx-ui.sh)
```

或先落盘再跑：

```bash
curl -fsSL https://raw.githubusercontent.com/GuuVa999/agsbx-ui/main/agsbx-ui.sh -o ~/agsbx-ui.sh
bash ~/agsbx-ui.sh
```

需要 root。首次运行会联网拉取上游脚本到 `~/.agsbx-ui/cache/`。

## 3. 安装到 PATH

```bash
git clone https://github.com/GuuVa999/agsbx-ui.git
cd agsbx-ui
bash install.sh
agsbx-ui
```

## 4. 菜单

- `1` 新建安装配置，选择协议和全局参数。
- `2` 复用上次配置重建。
- `3` 调用上游 `list` 显示节点信息。
- `4` 调用上游 `res` 重启服务。
- `5` 更新 Xray、Sing-box 或 Argo 内核。
- `6` 调用上游 `del` 卸载（执行前二次确认）。
- `7` 查看版本和运行状态。
- `8` 安装 Xray、Sing-box 或两者；SHA-256 校验成功后安装，不启动服务，已有文件跳过。
- `9` 本地监听检查：读取本机 `~/agsbx/xr.json` 和 `sb.json`，通过 `ss` 查询监听端口及进程，不建立客户端连接。
- `10` 全量 HTTPS 测试：使用 Python 3 临时生成客户端配置，逐个请求 `https://example.com/` 并校验返回正文。测试进程和配置在退出时清理，不更改防火墙和服务配置。需要 `python3`、`curl`、`iproute2`、内核支持及允许的外网连接；建议从非 root 账号执行。测试使用回环端连接，不代表公网入口、域名 DNS、Argo 固定隧道或客户端订阅已验证。

SS-2022 和 SOCKS5 按用户要求显示为跳过。NaiveProxy 需满足上游生成的 TLS/ALNS 配置；缺字段时脚本报告失败而不修改配置。测试失败只表示本机当前配置/内核无法通过该检查，不等同于所有客户端均不可用。

项目只检查当前安装目录中的节点。未配置协议的服务端不会生成入站，也不会出现在结果中。

## 5. 配置与安全

- 不自动开放防火墙端口；服务端安装仍由上游脚本执行。
- 安装内核会下载指定架构的 Xray/Sing-box 发布资产，并核对固定 SHA-256；已有同名文件不覆盖。
- 本地检查不读取或上传节点分享链接，不把密钥写入项目目录。
- `nodecheck.py` 是诊断辅助工具，仅启动短时本机客户端测试并清理自身临时配置。
- `last.cmd` 保存脱敏命令摘要，不可用于直接重放。

## 6. 测试与报告问题

```bash
bash -n agsbx-ui.sh
python3 -m py_compile nodecheck.py
bash test-menu.sh
```

请提交版本、操作系统、错误输出（注意先删去 UUID、密码、密钥、域名和 IP）。
