# 贡献指南

感谢你愿意改进 CronOwl！这个项目的目标是保持**轻量、可读、可审计**，所以在提交 PR 前请先确认方向。

## 适合的贡献

- 新的通用检查插件（例如：磁盘/内存/进程/HTTP 证书链/AIDE 封装）；
- 新的告警通道适配（飞书、钉钉、Slack、通用 Webhook）；
- 文档、示例、Runbook、故障排查经验；
- 修复脚本 bug、兼容性问题和测试。

## 提交前

1. 不要提交真实密钥、真实域名/IP、生产日志或状态文件；
2. 新脚本使用 `#!/usr/bin/env bash` 和 `set -uo pipefail`，并通过 `shellcheck`；
3. 给新检查写清楚：配置格式、触发条件、冷却时间、恢复行为；
4. 更新 README / `docs/alert-catalog.md`；
5. 运行本地测试：

```bash
find lib checks digest tests -name '*.sh' -print0 | xargs -0 -n1 bash -n
shellcheck -x -S warning lib/*.sh checks/*.sh digest/*.sh tests/*.sh install.sh
bash tests/smoke.sh
```

## 设计约定

- **只读优先**：检查脚本不自动修复、不自动重启业务；
- **配置驱动**：不要把站点信息写死在脚本里；
- **告警可行动**：每条告警都要说明“哪里、何时、发生了什么、怎么办”；
- **降噪内建**：对周期性失败提供冷却 / 阈值 / 状态比对；
- **可演练**：支持 `ALERT_DRY_RUN=1` 或 `DRY=1`，默认不误发生产群。

## 提交 PR

- 一个 PR 尽量只做一件事；
- 说明动机、测试方式和兼容性影响；
- 如果是新插件，先在 issue 里讨论接口，避免写完后才发现不符合项目风格。