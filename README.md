# agsbx-ui —— argosbx 交互式菜单壳

[快速开始](QUICKSTART.md) · [更新日志](CHANGELOG.md) · **[AI 与人工维护指南：如何更新脚本、测试和回退](AGENTS.md)**

给 [yonggekkk/argosbx](https://github.com/yonggekkk/argosbx) 的 `argosbx.sh` 增加中文终端菜单。交互层只负责收集环境变量并调用上游入口，不复制内核安装、配置生成和服务管理逻辑。

## VPS 一键安装并打开菜单

在有 Bash 和 curl 的 SSH 终端内执行：

```bash
bash -c 's=$(curl -fsSL https://raw.githubusercontent.com/GuuVa999/agsbx-ui/main/install.sh) && bash -c "$s" agsbx-install --run'
```

此命令会运行 GitHub 上的代码，请先确认信任来源。只安装交互菜单，实际部署需在菜单里手动选择执行。再次打开：

```bash
sbx
```

root 安装到 `/usr/local/bin/sbx`；普通用户安装到 `~/bin/sbx`，若目录不在 PATH，请直接用完整路径。安装器会在确认是本仓库旧版脚本后移除旧命令 `agsbx-ui`；`~/.agsbx-ui/` 状态目录和 `~/agsbx-ui.last` 保持原名，原有配置继续可用。安装器不会改动启动文件，不创建与上游 `agsbx` 同名的命令。重复安装可更新菜单。

**更新前先区分目标：** 更新交互菜单请重新运行上面的安装命令；刷新 Argosbx 上游脚本缓存用 `sbx --update`；更新代理内核用主菜单 `6`；管理证书用主菜单 `9`；Argo-suoha 由主菜单 `10` 每次下载官方最新脚本。只更新菜单不需要卸载或重建节点。

本地仓库也可以这样运行：

```bash
bash install.sh --run  # 使用同目录下的 agsbx-ui.sh
bash agsbx-ui.sh       # 不安装，直接打开菜单
```

## 菜单与上游入口

| 选项 | 作用 | 等价上游命令 |
|---|---|---|
| 1 | 安装，选择协议与全局项 | `变量... bash argosbx.sh` |
| 2 | 增减协议：在当前配置上添加或移除协议，保留全局项后重建 | `变量... bash argosbx.sh rep` |
| 3 | 复用上次填写的配置并重建 | `变量... bash argosbx.sh rep` |
| 4 | 显示节点信息 | `bash argosbx.sh list` |
| 5 | 重启服务 | `bash argosbx.sh res` |
| 6 | 更新内核 | `bash argosbx.sh upx`、`ups` 或 `upa` |
| 7 | 卸载上游服务及配置，不是仅删除菜单 | `bash argosbx.sh del` |
| 8 | 状态 / 版本检查 | 菜单自带 |
| 9 | 域名与 IP 证书管理 | 先查看本地状态，确认后调用 [acme-yg](https://github.com/yonggekkk/acme-yg) |
| 10 | Argo-suoha 独立隧道（VMess/VLESS，无需公网 IP） | 确认后调用 [ttttwei/Argo-suoha](https://github.com/ttttwei/Argo-suoha) 官方 `suoha.sh` |

首次安装、重建、增减协议在收集完问答后直接执行，不再额外询问“确认执行？”；菜单 `4` 查看节点、`5` 重启、`6` 更新内核会打印等价命令后直接执行。涉及删除或外部工具的入口仍保留各自的一次确认：菜单 `7` 卸载前询问“确认卸载？”，菜单 `9` 证书和菜单 `10` Argo-suoha 在下载运行前确认；菜单 `3` 仍会先问是否修改上次配置。

V2.3.0 起主菜单编号为：`2` 增减协议，原 `2-9` 顺延为 `3-10`（重建 `3`、节点信息 `4`、重启 `5`、更新内核 `6`、卸载 `7`、状态 `8`、证书 `9`、Argo-suoha `10`）。从 V2.2.0 及更早版本升级时请留意编号变化。

证书管理需要 root。证书和私钥位于 `/root/ygkkkca/`。上游证书工具可能安装依赖或改写系统 DNS，80 端口模式会强制释放端口，重新申请或卸载可能删除已有证书。操作前请备份。申请后需在安装或重建节点时启用域名/IP 证书，不会自动切换现有节点。

### Argo-suoha 独立隧道

主菜单 `10` 是独立于 Argosbx 的 [Argo-suoha](https://github.com/ttttwei/Argo-suoha) 入口，适合没有公网 IP 或 NAT 的机器。它需要 root；先确认，再下载官方 `suoha.sh` 到临时文件，校验后从 `/root` 运行，交互流程由官方脚本接管。

- **两种模式：** 梭哈模式不需要域名，重启后失效；服务模式需要 Cloudflare 托管域名，重启后保留，安装后可用 `suoha` 命令管理。
- **端口：** 节点链接使用 Cloudflare 边缘的 `80/443`，VPS 本地 Xray 只监听 `localhost` 的随机端口，不占用本地 `80`，因此不会直接占用 acme-yg 的 80 端口。但它会结束系统中命令行含 `xray` 的进程，并写入 `/lib/systemd/system/xray.service`、`cloudflared.service`，卸载会删除 `~/.cloudflared`；如果已安装 Argosbx，请先备份，谨慎同时使用。
- **不会自动做的事：** 本菜单不会自动放行或关闭防火墙端口，不会自动卸载 Argo-suoha，也不会自动重建 Argosbx 节点。
- **使用前：** 官方脚本会下载 Xray/cloudflared，可能安装 `unzip` 等依赖；服务模式会登录 Cloudflare 并写入 systemd 单元。只更新菜单时重新运行上方安装命令；Argo-suoha 自身的脚本在每次从菜单 `10` 打开时重新下载。

其它入口：

```bash
sbx --version   # 本壳版本 + 上游版本
sbx --update    # 尝试刷新上游缓存，不更新交互壳
sbx --help
```

原版自动化方式仍然可用，例如在已下载上游脚本的目录中：

```bash
vlpt="443" vmpt="8443" warp="s4" sub="y" bash argosbx.sh
```

## 交互问答与上游变量

输入 `8` 或 `1 4 8` 后按一次回车就进入端口设置。重复编号自动去重；单独输入 `0` 或 `q` 返回主菜单。编辑已有配置或使用主菜单 `2` 时，可用 `-编号` 移除协议（例如 `-2` 移除 Vless-xhttp-reality-enc），也可在同一行混合添加和移除（例如 `3 -8`）；至少要保留一个协议，移除全部会被撤销。协议变量存在即启用，值为端口，空值表示随机。

主菜单 `2` 会读取 `~/.agsbx-ui/last.env`，列出全部协议的“已选/未选”状态；只修改协议集合，保留全局项和未移除协议的端口，只为新添加的协议询问端口，确认有变化后直接调用上游 `rep` 重建。没有变化时不会重建。如果移除的协议正是 Argo 隧道主协议，会同时关闭 Argo 隧道配置（清除 `argo`、`agqc`、`agn`、`agk`）；重新启用需在菜单 `1`/`3` 的全局配置里设置。

| 变量 | 协议 | 内核 |
|---|---|---|
| `vlpt` | Vless-tcp-reality-enc | Xray |
| `xhpt` | Vless-xhttp-reality-enc | Xray |
| `vxpt` | Vless-xhttp-enc（Argo 固定隧道） | Xray |
| `vwpt` | Vless-ws-enc | Xray |
| `xupt` | Vless-xhttp-tls-UDP | Xray |
| `xcpt` | Vless-xhttp-tls-TCP/UDP | Xray |
| `vmpt` | Vmess-ws | Sing-box |
| `hypt` | Hysteria2 | Sing-box |
| `tupt` | Tuic | Sing-box |
| `anpt` | AnyTLS | Sing-box |
| `snpt` | Snell-v6 | Sing-box |
| `nvpt` | Naiveproxy（需先开 `alns`） | Sing-box |
| `arpt` | Any-reality | Sing-box |
| `sspt` | Shadowsocks-2022 | Sing-box |
| `sopt` | Socks5 | Sing-box |

### 全局项

| 变量 | 作用 |
|---|---|
| `uuid` | UUID 密码（空=随机） |
| `reym` | Reality 域名（空=apple.com） |
| `alns` | `y`=启用域名/IP 证书 TLS |
| `cfip` | CDN 优选 IP 域名（最多 2 个，空格分隔） |
| `cdnym` | CF 解析 IP 的域名（回源/80 端口 CDN） |
| `hyjpt` | Hysteria2 端口跳跃（如 `123:456 789`） |
| `warp` | WARP 出站组合（15 种：`s s4 s6 x x4 x6 s4x4 s4x6 s6x4 s6x6 sx4 sx6 s4x s6x sx`） |
| `name` | 节点名前缀 |
| `ippz` | 导出 IPv4(`4`) / IPv6(`6`) |
| `oap` | `y`=开放所有端口，通常应保持关闭 |
| `sub` / `subid` / `subpt` | 本地订阅链接开关 / 密码 / 端口 |
| `argo` / `agqc` / `agn` / `agk` | Argo 主协议 / UDP 模式 / 固定域名 / Token |

## 目录与安全

```text
~/.agsbx-ui/
  cache/argosbx.sh    上游脚本缓存
  last.env            上次填写的变量表（供 rep 复用）
  last.cmd            上次预览的参数与子命令
~/agsbx-ui.last       last.cmd 的副本
~/agsbx/              上游自己的安装目录
```

菜单在真正调用上游前把本次输入写入 `last.env`（首次安装与 `rep` 流程），该文件仍可能包含明文 UUID、订阅密码和隧道 Token。建议在私有终端中使用，先执行 `umask 077`，检查已有文件访问权限，不要分享终端截图或状态文件。执行 rep 前请核对所有变量并备份配置。

## 跟随更新和适配点

启动和调用时尝试从 GitHub Raw 下载上游 `main/argosbx.sh`，失败时可能沿用缓存。上游仍可能需要联网下载依赖。版本号不代表兼容性保证；变更前建议备份，先在测试机核对新版 `argosbx.sh`、`index.html`，再验证安装、list、rep 和各内核操作。上游入口更新不会自动给菜单增加字段。

1. 新协议：更新 `PROTO_VARS`、`proto_desc()` 和相关依赖条件。
2. 新全局项：更新 `GLOBAL_ORDER`，在 `menu_global()` 增加提问、校验和写入。
3. 子命令或入口变动：检查 `main()`、`run_upstream()` 与 `AGSBX_RAW`。
4. 变量改名、取值或默认值变更：同步所有引用，先迁移旧的 `last.env`，不要盲目复用。
5. 如有不兼容，暂停执行并固定到已核对的上游版本后再测试；仅恢复缓存不能阻止联网刷新。

详细的上游比对、离线测试、版本发布和回退流程见 [AGENTS.md](AGENTS.md)。

## 兼容性

- 菜单依赖 Bash、curl 或 wget、awk、sed、grep 与常用 Linux 工具。Alpine 请先安装 Bash，不能用 ash 直接运行菜单。
- 安装 argosbx 时所需权限由上游脚本决定，涉及系统服务、iptables 或证书操作的功能通常需要 root。
