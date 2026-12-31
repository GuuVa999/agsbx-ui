# agsbx-ui 更新日志

记录的是本仓库交互菜单的变化，不是 Argosbx 内核或证书工具的版本。按时间倒序排列，版本号以脚本自报为准。维护者请先看 [AGENTS.md](AGENTS.md)。

## 2026-12-31 · V2.2.0 — 新增 Argo-suoha 独立隧道入口

- 主菜单新增 `9）Argo-suoha 独立隧道`，调用 [ttttwei/Argo-suoha](https://github.com/ttttwei/Argo-suoha) 官方 `suoha.sh`，不复制其业务逻辑。进入后先显示 `/opt/suoha` 安装状态，说明梭哈模式（临时、重启失效）和服务模式（需要 Cloudflare 托管域名）的区别。
- 需用户确认后才把官方脚本下载到 `/root` 下的临时文件，校验 Bash 文件头、`suoha` 标识和 `bash -n` 后，从 `/root` 运行；保留官方脚本的交互输入。需要 root 权限，不自动修改防火墙、不自动卸载、不自动重建 Argosbx 节点。
- 明确提示与 Argosbx 的隔离关系：Argo-suoha 的节点链路走 Cloudflare 边缘 `80/443`，VPS 本地 Xray 只监听 `localhost` 随机端口，**不占用本地 `80` 端口**；但官方脚本会结束系统中命令行含 `xray` 的进程，并写入 `/lib/systemd/system/xray.service`、`cloudflared.service`，卸载会删除 `~/.cloudflared`。检测到已安装 Argosbx 时额外警告，避免误中断现有 Xray 节点。
- 同步更新 `--help` 的上游调用说明；主菜单保持 `8` 证书管理、`9` Argo-suoha，协议列表编号不变。
- 验证：`bash -n agsbx-ui.sh`、`--help`、`--version`、模拟上游取消/确认运行、临时文件清理和原有菜单回归；**未在真实 VPS 运行 Argo-suoha 服务模式，未实测真实证书签发或续期**。

## 2026-12-30 · V2.1.3 — 菜单命令改为 sbx

- 安装后的菜单命令由 `agsbx-ui` 改为 `sbx`；`--help`、`--version` 和横幅同步改名。
- 安装器写入 `/usr/local/bin/sbx` 或 `~/bin/sbx`，仅当旧文件确属本仓库脚本时才移除旧命令 `agsbx-ui`。状态目录 `~/.agsbx-ui/`、`~/agsbx-ui.last` 与上游 `agsbx` 命令均不变，已有配置继续可用。
- 验证：沙箱实测安装、旧命令清理、同名外部脚本未被误删、`sbx --help` 与 `--version` 输出；菜单回归用例通过。未在真实 VPS 重装。

## 2026-12-30 · V2.1.2 — 端口提示显示协议全名

- 选择确认、端口提问、随机端口、错误提示和端口汇总改用协议全名。执行命令、变量名和协议编号不变。
- 重新运行安装器即可更新菜单。使用模拟上游验证了 15 个协议、重复选择、随机与无效端口、额外启用 Naiveproxy、重建和节点查询，未部署真实服务。
- [修正发布内容](https://github.com/GuuVa999/agsbx-ui/commit/38c9a5b27c9e115e3c42b605eb612673439b3454)：首次发布时把 Argo 主协议为空或无效的处理写回了旧逻辑，导致残留的隧道参数不会被清除。已恢复为输入有误即关闭 Argo，并重新比对远端与本地文件指纹。

## 2026-12-30 · V2.1.1 — [重新配置与 Argo 默认值](https://github.com/GuuVa999/agsbx-ui/commit/df675dbfcd5e0a264691d5721aa255d5b1331c42)

- 菜单 1 检测到已安装时追加 `rep`。询问是否启用 Argo 时回车默认关闭，并清理旧隧道参数。确认执行后才保存本次配置。
- 通过模拟上游验证首次安装、重建、取消和隧道开关。升级菜单请重新运行安装器。

## 2026-12-30 · 维护文档（不改脚本版本）

- 新增 AI 与人工维护指南、离线检查示例和更新日志，补充 README 的证书管理与更新说明。
- 仅文档变更。已使用 V2.1.0 和模拟上游验证离线示例；已有 V2.1.0 的 VPS 无需重新安装。

## 2026-12-30 · V2.1.0 — [证书管理](https://github.com/GuuVa999/agsbx-ui/commit/7c5b93fff7751b04a1b310ad8b1e18da984468a0)

- 主菜单新增 `8`：先检查本地证书和私钥文件，安装 OpenSSL 时可显示证书主体及到期时间；确认后调用 `yonggekkk/acme-yg`。
- 支持进入上游的申请、查询、续期和删除入口。不会自动重建节点；使用证书时仍需在节点配置中启用相应选项。协议列表 `8` 仍为 Hysteria2。
- 验证范围：模拟确认、取消、下载失败、交互传递和临时文件清理；未进行真实证书签发。升级旧菜单请重新运行安装器。

## 2026-12-30 · V2.0.1 — 协议选择和显示

- [单行选择](https://github.com/GuuVa999/agsbx-ui/commit/aeb10bbe2f86813774dc0e99bfaaa32e5dc5161d)：单选或多选只需一次回车，重复编号去重，错误输入整行重试，`0` 或 `q` 返回主菜单。
- [菜单文字调整](https://github.com/GuuVa999/agsbx-ui/commit/481f20a1b0efd94d6596f4d256512a3f7e77faf8)：隐藏主菜单及协议列表中的内部命令和变量代号，不改实际脚本命令、变量或编号。此调整未另改版本号。

## 2026-12-30 · V2.0.0 — 交互菜单及远程安装

- [初始菜单](https://github.com/GuuVa999/agsbx-ui/commit/d0e4357e7fab8b181d831b506e1f22b8e67f0f81)：通过环境变量调用 Argosbx，提供协议设置、重建、节点查询、重启、内核更新和卸载入口。
- [远程安装](https://github.com/GuuVa999/agsbx-ui/commit/5e4117c49af7cbe6f3f1f1dd85e778e5365c4da6)及[启动命令修正](https://github.com/GuuVa999/agsbx-ui/commit/414e3d6227f4edefc35266f6f886871648964368)：安装前检查菜单脚本，支持 `--run` 并保留 SSH 交互输入。

---

后续记录建议包含：日期、菜单版本、用户可见变化、兼容性与升级要求、实际验证和未验证范围。只写已完成的改动，不把计划或未实测结果当成发布事实。
