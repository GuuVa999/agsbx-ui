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

1. **问**：把每个变量问清楚（协议/端口/全局项）；
2. **组装**：生成同样的环境变量；
3. **调用**：`env 变量=值 bash argosbx.sh [子命令]`。

上游逻辑（写配置、下内核、起服务、出节点）**一行都没抄**，所以：

- 上游更新 → 壳不用改就能用（协议实现、CDN/WARP 组合逻辑全在上游）；
- 上游**新增变量/协议** → 只改壳顶部的两个列表（见第 5 节）。

上游脚本本身每次运行都从 GitHub Raw 拉取（和官方一行命令等价），缓存在
`~/.agsbx-ui/cache/argosbx.sh`，断网时用缓存兜底 —— 这就是「跟着项目更新」的机制。

## 2. 安装与使用

```bash
# 方式 A：装成全局命令（推荐）
bash install.sh
agsbx-ui

# 方式 B：不安装，直接跑
bash agsbx-ui.sh
```

菜单项：

| 选项 | 作用 | 等价上游命令 |
|---|---|---|
| 1 | 安装 / 重新配置（选协议 + 全局项） | `变量... bash argosbx.sh` |
| 2 | rep：复用上次配置重建 | `变量... bash argosbx.sh rep` |
| 3 | list：显示节点信息 | `bash argosbx.sh list` |
| 4 | res：重启服务 | `bash argosbx.sh res` |
| 5 | 更新内核 | `bash argosbx.sh upx\|ups\|upa` |
| 6 | del：卸载 | `bash argosbx.sh del` |
| 7 | 状态 / 版本检查 | 壳自带（不调上游） |

其它入口：

```bash
bash agsbx-ui.sh --version   # 本壳版本 + 上游版本
bash agsbx-ui.sh --update    # 强制刷新上游缓存
bash agsbx-ui.sh --help
```

## 3. 交互问答怎么对应上游变量

### 协议（存在即启用；值=端口，空=随机）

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
| `oap` | `y`=开放系统所有端口（执行一次） |
| `sub` / `subid` / `subpt` | 本地订阅链接开关 / 密码 / 端口 |
| `argo` / `agqc` / `agn` / `agk` | Argo 主协议 / UDP 模式 / 固定域名 / Token |

壳只在**相关协议被选中时**才问对应问题（例如选了 reality 系才问 `reym`，选了
`vmpt/vxpt/vwpt/xcpt` 才问 `cfip`/`cdnym`），避免生成无效变量。

## 4. 目录与文件

```
~/.agsbx-ui/
  cache/argosbx.sh    上游脚本缓存（每次运行自动刷新，断网兜底）
  last.env            上次的变量表（供 rep 复用）
  last.cmd            上次的完整命令行（排错/复现）
~/agsbx-ui.last       同上，方便直接 cat
~/agsbx/              上游自己的安装目录（内核/配置/节点文件）
```

## 5. 上游接口变了怎么办（适配点清单）

只看两个列表 + 一处调用：

1. **新增协议变量** → 改 `PROTO_VARS`（第 28 行）并给 `proto_desc()` 加一行说明。
2. **新增全局变量** → 改 `GLOBAL_ORDER`（第 30 行），在 `menu_global()` 里加一段
   `ask ...; kv_put 变量 "$ASK_VALUE"`。
3. **新增子命令**（类似 list/res/rep）→ 在 `main()` 的 case 里加分支，调
   `run_upstream <子命令>`。
4. **上游改了变量名** → 只需改列表里的名字，壳不用动逻辑。
5. **上游把某个变量改成必填/取值变了** → 改对应 `ask` 的校验。

> 判断上游有没有变：`bash agsbx-ui.sh --update` 后看版本号；
> 或 `curl -s .../argosbx.sh | sed -n '7p'` 看上游那一行 `for v in ...` 的变量表。

## 6. 兼容性

- 依赖：`bash`、`curl` 或 `wget`、`awk`/`sed`/`grep`（VPS 默认都有）。
- 不用 bash 关联数组（用临时键值文件），bash 3.x/4.x/5.x 均可。
- 需要 root（上游本身要求 root）。
- 支持 Alpine / Debian / Ubuntu（上游支持的系统）。

## 7. 与「一行命令」共存

壳不会改上游的安装方式：`agsbx` 快捷命令、`~/agsbx/` 目录、crontab、systemd
服务都由上游自己创建。想不用壳了，直接 `agsbx del` 或 `bash agsbx-ui.sh` 选 6 即可。
