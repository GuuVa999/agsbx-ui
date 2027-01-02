# agsbx-ui 维护指南（AI 与人工维护者）

这是 [GuuVa999/agsbx-ui](https://github.com/GuuVa999/agsbx-ui) 的交接文档。**先读本文件、[更新日志](CHANGELOG.md) 和 [README](README.md)，再看当前分支的实际代码。** 本文以 V2.3.1 为基线，不要把历史对话、旧截图或行号当成最新实现。

## 1. 先判断要更新什么

| 用户说的“更新” | 应采取的操作 | 不要误用 |
|---|---|---|
| 改菜单、提示、流程、修复交互问题 | 修改本仓库 `agsbx-ui.sh`，测试后发布；VPS 重新运行安装器 | `sbx --update` 不更新菜单 |
| 更新 Argosbx 上游脚本 | `sbx --update` 仅尝试刷新缓存 | 不会自动适配新增字段，也不等于更新内核 |
| 更新 Xray、Sing-box、Argo 内核 | 主菜单 6，分别交给上游 `upx`、`ups`、`upa` | 不为此改安装器或重建节点 |
| 管理证书 | 主菜单 9，确认后独立调用 `acme-yg` | 不要自动签发、续期、删除或重建节点 |
| 管理 Argo-suoha 独立隧道 | 主菜单 10，确认后下载运行 ttttwei/Argo-suoha 的 `suoha.sh` | 不要与 Argosbx 的 Argo 混淆；它可能结束 xray 进程并写 xray.service/cloudflared.service，不自动操作生产 VPS |
| 只写说明 | 改 Markdown，记录真实提交 | 不改脚本、不虚增版本号 |

**仓库只做终端交互。** 生成节点配置、下载内核、管理服务由 Argosbx 负责；证书业务由 acme-yg 负责。不要复制上游脚本到仓库，不要假设上游支持未经核实的命令行参数。用户请求改代码或上传 GitHub，不等于授权你在生产 VPS 执行部署、开放端口、重建、卸载或操作证书。

## 2. 改动位置速查

| 改动 | 在 `agsbx-ui.sh` 中查找 | 联动检查 |
|---|---|---|
| 主菜单文字、编号及分发 | `main()`、`banner()` | 同时核对显示与 `case`，不要让旧编号指向新动作 |
| 协议名称、顺序、多选、端口 | `PROTO_VARS`、`proto_desc()`、`menu_protocols()`、`prompt_protocol_ops()`、`ask_port()`、`menu_edit_protocols()` | 协议名称来自 `proto_desc()`，端口提示经 `proto_name()` 取首个词；协议编号由数组顺序决定；`-编号` 移除，至少保留一个协议 |
| 新增全局项或依赖条件 | `GLOBAL_ORDER`、`menu_global()`、`menu_edit_protocols()` | `kv_set`、`kv_put`、`kv_del`、`clear_argo`、`show_selection()`、`build_cmd_string()` |
| 安装和重建 | `menu_install()`、`menu_rep()`、`menu_edit_protocols()`、`save_state()`、`load_state()` | 旧 `last.env` 兼容，区分空值、默认值和取消；`run_upstream()` 在实际调用上游前保存状态 |
| 下载、缓存、版本识别 | `AGSBX_RAW`、`fetch_upstream()`、`resolve_upstream()`、`upstream_version()` | `main()` 中 `--version` 和 `--update`；检查失败时是否沿用旧缓存 |
| 实际执行、快捷命令 | `run_upstream()`、`menu_shortcut()`、`menu_del()` | 预览字符串不是执行入口；真实参数来自键值表和位置参数；不再有统一“确认执行？”，卸载确认在 `menu_del()` |
| 证书管理 | `cert_status()`、`open_acme()`、`menu_cert()` | `menu_global()` 的 `alns` 开关和上游证书路径 |
| Argo-suoha 独立隧道 | `suoha_status()`、`open_suoha()`、`menu_suoha()` | 只在确认后下载官方脚本；状态只读，不自动删除/卸载/改防火墙 |
| 安装路径、下载地址、安装后启动 | `install.sh` | `README.md`、`QUICKSTART.md`、远程安装和本地安装两条路径 |

### 必须保留的使用习惯

- 主菜单、协议列表显示中文说明和协议名称，不展示 `rep`、`sspt` 等内部代号。**隐藏显示不等于删除命令**；保留原有变量名、子命令、执行预览和自动化用法。仅改文案时不顺手重写逻辑。
- V2.3.0 起主菜单编号为：`1` 安装、`2` 增减协议、`3` 复用配置重建、`4` 查看节点、`5` 重启、`6` 更新内核、`7` 卸载、`8` 状态、`9` 证书、`10` Argo-suoha。后续新选项优先追加，不要随意重排当前编号。
- 主菜单 `9` 是证书管理；协议列表 `8` 是 Hysteria2（`hypt`），`14` 是 Shadowsocks-2022（`sspt`）。
- 主菜单 `10` 是 Argo-suoha 独立隧道；它是独立项目，不是 Argosbx 的 Argo 协议，不占用本地 80，但会结束 xray 进程并写入自己的 systemd 单元，菜单必须先确认再运行。
- 主菜单 `2` 是增减协议：读取 `last.env`，保留全局项与未移除协议的端口，只为新增协议询问端口，有变化才直接 `rep` 重建。协议选择行中 `-编号` 表示移除（如 `-2`），可与添加混写（如 `3 -8`）；至少保留一个协议，移除全部会回滚本次输入；移除 `argo` 指向的主协议时同时 `clear_argo`。
- 菜单 `1`/`2`/`3`/`4`/`5`/`6` 打印等价上游命令后直接执行，`run_upstream()` 不再询问“确认执行？”。保留 `menu_del()`（菜单 `7`）的“确认卸载？”以及菜单 `9` 证书、菜单 `10` Argo-suoha 各自的运行前确认。菜单 `3` 的“修改配置后再执行？”仍保留。
- 协议选择输入 `8` 或 `1 4 8` 后按一次回车进入端口设置；重复编号去重；无效编号整行重试；在已有配置上可用 `-编号` 移除；单独 `0` 或 `q` 立即返回，不进入全局配置。保留 SSH 标准输入，不能让下载管道吃掉交互输入。
- `sbx` 是本仓库命令（旧名 `agsbx-ui` 由安装器在确认是本仓库脚本后移除），`agsbx` 是上游命令。不要建同名软链接。保持 Bash 低依赖，不要求用户安装 Python、Node 或图形界面。
- `install.sh` 检查 Bash 文件头、行首的 `main "$@"` 和 `bash -n`。改入口时同步检查安装器，否则可能出现“本地能跑，远程装不上”。不要把入口改动混在纯菜单修复中。

## 3. 跟进上游的步骤

1. 读取目标分支最新提交及相关文件，记下修改前的提交 SHA。用 Git 时先确认 `git status --short`，有未提交改动不要覆盖。用 GitHub API 时先核对分支和文件 SHA；如远端已变化，重新读取、合并并重测，不强推。
2. 对照 [Argosbx 主脚本](https://github.com/yonggekkk/argosbx/blob/main/argosbx.sh) 的变量存在性判断、默认值、命令分发和配置读取，再对照 [网页生成器](https://github.com/yonggekkk/argosbx/blob/main/index.html) 的字段与约束。证书相关另看 [acme-yg README](https://github.com/yonggekkk/acme-yg) 和 [acme.sh](https://github.com/yonggekkk/acme-yg/blob/main/acme.sh)。记录核对的上游提交，按函数或变量搜索，不依赖固定行号。
3. 区分改动类型：上游仅改内核实现时通常不用改壳；新增协议需追加变量、名称和条件；改名或删除变量需同步预览、执行、输入校验和历史状态。旧值不能安全迁移时提示重新配置，不静默套用。不要只看版本字符串判断兼容性。
4. 本壳先收集 `键=值`，再通过 `env` 调用 `bash <本地缓存路径> [子命令]`。例如 `hypt=` 表示启用并随机分配端口；没有 `hypt` 表示未选。空协议值用 `kv_set`，不要用会跳过空值的 `kv_put`。`kv_put` 也不会清掉旧值。不要 `eval` 预览或 `source` 状态文件。
5. V2.3.0 起 `run_upstream()` 在实际调用上游前保存状态（首次安装与 `rep`），不再先询问“确认执行？”；`last.env` 是上次填写的值，不保证上次部署成功。`last.env`、`last.cmd`、`~/agsbx-ui.last`、`~/agsbx/sh.txt` 和终端输出可能含明文凭据。只用虚构测试数据，不上传这些文件、私钥或带凭据的日志。
6. 证书工具需要 root，使用 `/root/ygkkkca/cert.crt`、`private.key`。`cert_status()` 不是证书链或密钥匹配验证。菜单 9 先检查本地状态，用户确认后才下载运行；保持与安装时上游 `alns=y` 的调用路径分离。上游工具可能改 DNS、安装依赖、强制释放 80 端口或删除原证书，不要在日常测试中运行真实工具。

## 4. 发布前验证

在仓库根目录用 **Bash** 运行。以下示例适用于 V2.3.1 问答顺序，依赖 `timeout`。它使用独立 HOME、模拟下载器和模拟上游，不安装服务。先检查待测代码没有改为绝对路径下载或绕过模拟环境；网络隔离测试机更稳妥。

```bash
(
  set -eu
  bash -n agsbx-ui.sh
  bash -n install.sh
  bash agsbx-ui.sh --help >/dev/null
  d=$(mktemp -d)
  trap 'rm -rf "$d"' EXIT
  export HOME="$d" AGSBX_UI_DIR="$d/ui" PATH="$d:$PATH"
  mkdir -p "$d/ui/cache"
  printf '#!/bin/sh\nexit 1\n' > "$d/curl"
  cp "$d/curl" "$d/wget"
  chmod +x "$d/curl" "$d/wget"
  printf '%s\n' '#!/bin/bash' 'echo "mock:$*" >> "$HOME/calls"' > "$d/ui/cache/argosbx.sh"
  # 首次安装：Hysteria2 重复编号去重，安装和查看节点都直接执行
  printf '%s\n' 1 '8 8' 9443 '' n '' n '' '' n n n '' 4 '' 0 | timeout 15 bash agsbx-ui.sh > "$d/log" 2>&1
  grep -q '再见' "$d/log"
  test "$(grep -o 'Hysteria2 端口（回车' "$d/log" | wc -l)" -eq 1
  grep -qx 'hypt=9443' "$d/ui/last.env"
  test "$(cat "$d/calls")" = "$(printf 'mock:\nmock:list')"
  ! grep -q '确认执行' "$d/log"
  # 菜单 2：同一行添加 1、移除 8，只为新协议问端口，然后直接重建
  : > "$d/calls"
  printf '%s\n' 2 '1 -8' 8443 '' 0 | timeout 15 bash agsbx-ui.sh > "$d/log" 2>&1
  grep -qx 'vlpt=8443' "$d/ui/last.env"
  ! grep -q '^hypt=' "$d/ui/last.env"
  test "$(cat "$d/calls")" = 'mock:rep'
  # 菜单 2：重加已选协议并移除另一个协议，保留原端口与全局项
  printf '%s\n' 'vlpt=8443' 'hypt=9443' 'name=kept' > "$d/ui/last.env"
  : > "$d/calls"
  printf '%s\n' 2 '-1 1 -8' '' 0 | timeout 15 bash agsbx-ui.sh > "$d/log" 2>&1
  grep -qx 'vlpt=8443' "$d/ui/last.env"
  ! grep -q '^hypt=' "$d/ui/last.env"
  grep -qx 'name=kept' "$d/ui/last.env"
  test "$(cat "$d/calls")" = 'mock:rep'
  # 菜单 2：移除最后一个协议应回滚，且不触发重建
  : > "$d/calls"
  printf '%s\n' 2 '-1' 0 '' 0 | timeout 15 bash agsbx-ui.sh > "$d/log" 2>&1
  grep -qx 'vlpt=8443' "$d/ui/last.env"
  grep -q '至少需要保留一个协议' "$d/log"
  test ! -s "$d/calls"
  echo '通过：协议去重、端口传值、直接执行、增减协议、回滚和退出'
)
```

这段示例通过 `last.env` 与模拟上游调用记录检查行为，不代表实际签发证书或部署节点成功。问答顺序、提示词或保存时机改变时同步更新测试。按本次改动额外验证：

- 输入为空、错误编号、单选、多选、`0`、`q` 和输入流结束；确认不会无限循环或误执行。
- 用模拟上游核对选中、未选中、随机端口、带空格的值和子命令；确认取消卸载不会调用上游。测试时清除已有同名环境变量，避免结果被污染。
- 下载失败时分别验证有缓存和无缓存；`--update` 即使使用旧缓存也可能返回成功，要比对实际内容。证书入口另测取消、非 root、下载失败和模拟交互。
- 若改安装器，在一次性环境分别测试本地 `bash install.sh`、远程启动、升级覆盖和失败保留旧版。root 安装路径固定，单改 HOME 不能隔离它。
- 增减协议：添加、移除、同一行混合操作、重复编号、无效格式（如 `-0`、`-16`、超范围编号）、移除全部回滚、无变化不重建、新协议端口为空（随机）或非法值、移除 Argo 主协议时 `argo/agqc/agn/agk` 一并清除、没有 `last.env` 时的提示。
- 菜单 `2` 同一行先移除再重新添加一个已有协议、同时移除另一个协议时，检查原端口保留，且只有真实新增协议才询问端口。
- 执行确认：菜单 `2`/`3`/`4`/`5`/`6` 以及安装/重建直接执行；菜单 `7` 取消时不调用上游、确认后只询问一次“确认卸载？”；菜单 `9`/`10` 的独立确认仍保留。
- 在 Windows/MSYS 等进程启动较慢的环境，可临时把示例中的 `timeout 15` 调大（如 `120`）；真实 Linux 环境保持 `15` 即可。调大后仍失败要按真实问题排查，不要直接跳过断言。

## 5. 发布与回退

1. 只提交需求相关文件。脚本功能更新时检查 `main()` 中的菜单版本号，小修建议递增补丁号，新增功能建议递增次版本号。上游版本由缓存解析，不要手工冒充。纯文档更新不改脚本版本。
2. 在 [CHANGELOG.md](CHANGELOG.md) 顶部按实际变更补日期、版本、影响、升级方式和验证范围。涉及安装或菜单时同步 README 和 QUICKSTART；维护流程变化时更新本文件。检查 `git diff --check` 和差异，确认无凭据和无关文件。
3. 按用户授权提交或开 PR。发布到 `main` 后重新读取远端文件，核对 SHA 或内容，提供提交链接、升级命令、已测项目和未测项目。没有推送成功就说明未发布，不要把模拟测试写成真实 VPS 实测。
4. VPS 更新菜单：用 [README](README.md) 的安装命令重新安装。先备份已安装的 `sbx` 到私有目录；只回退菜单时恢复备份，或在含有旧版两个脚本的可信检出目录里运行 `bash install.sh`。只下载旧 `install.sh` 仍可能拉取 `main` 的新菜单。
5. 回退菜单不会回退上游脚本、内核、证书或节点配置。上游兼容性异常时暂停生产操作；仅替换缓存会被下次联网刷新覆盖。仓库需要撤销时优先用新提交回退目标差异，不重写共享历史。
