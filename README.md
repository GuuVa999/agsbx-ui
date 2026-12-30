# agsbx-ui —— argosbx 交互式菜单壳

给 [yonggekkk/argosbx](https://github.com/yonggekkk/argosbx) 这个**无交互**（全用环境变量传参）的代理部署脚本增加 VPS 交互菜单。

## 快速开始

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/GuuVa999/agsbx-ui/main/agsbx-ui.sh)
```

或安装到 PATH：

```bash
git clone https://github.com/GuuVa999/agsbx-ui.git
cd agsbx-ui
bash install.sh
agsbx-ui
```

需要 root 安装上游服务。首次运行会联网获取上游脚本到 `~/.agsbx-ui/cache/`。

## 菜单

- `1` 新建安装配置；`2` 复用上次配置重建。
- `3` 查看节点信息；`4` 重启服务；`5` 更新 Xray、Sing-box 或 Argo 内核。
- `6` 卸载（执行前确认）；`7` 查看状态与版本。
- `8` 安装 Xray、Sing-box 或两者。SHA-256 校验成功后安装，不启动服务；已有同名文件跳过。
- `9` 本地监听检查：读取 `~/agsbx/xr.json`、`sb.json`，用 `ss` 检查监听端口和进程，不建立客户端连接。
- `10` 全量 HTTPS 测试：对当前配置的支持协议启动临时本机客户端，经回环地址连接现有服务端，再请求 `https://example.com/` 并检查正文。临时配置和客户端进程在退出时清理，不改防火墙和服务端配置。

测试需要 Python 3、`curl`、`ss`（iproute2）和内核；建议从非 root 账号运行。使用回环连接，不代表公网入站、域名 DNS、Argo 隧道或其他客户端订阅已验证。SS-2022/SOCKS5 按需求跳过；NaiveProxy 只在上游配置含有受支持的入站和认证字段时测试。无协议配置时不会凭空生成测试结果。失败表示当前主机、内核或配置未通过此检查，不代表所有客户端均不可用。

## 安全和限制

- 不自动开放防火墙端口；正式服务部署交由上游脚本。
- 内核下载后校验发布资产 SHA-256；不覆盖同名文件。
- 节点健康测试只读取本地配置，临时测试配置不写入项目目录，不上传节点分享链接。
- 运行前请确认拥有服务器操作权限，并避免把 UUID、密码、密钥或域名贴到公开问题中。

## 测试

```bash
bash -n agsbx-ui.sh
python3 -m py_compile nodecheck.py
bash test-menu.sh
```
