# Security Policy

## Supported versions

| Version | Supported |
|---|---|
| 0.3.x | ✅ |
| 0.2.x | ✅ |
| 0.1.x | ✅ |

## Reporting a vulnerability

**请不要在公开 Issue 中提交漏洞细节、真实密钥或生产地址。**

请通过 GitHub 仓库的 **Security → Report a vulnerability**（Private vulnerability reporting）私下提交，内容建议包含：

- 受影响的版本 / 文件；
- 复现步骤或 PoC；
- 影响范围（是否能导致命令执行、凭据泄漏、告警伪造等）；
- 你建议的修复方式（可选）。

我们会在确认后尽快回复，并在修复发布后致谢（如你愿意）。

## 安全模型与已知边界

CronOwl 设计为在受信任的主机上由 root 运行：

- 配置文件 `cronowl.env` / `site.conf` 是受信任的 Shell 文件，**不要让低权限用户可写**；
- 告警脚本会通过 `curl` 访问外部告警 API，请保护 Webhook 与企微 Secret；
- 检查脚本只读运行，不自动修改业务配置；
- `OWL_AGENT_CMD` 是受信任配置，会通过 `bash -c` 执行；只配置可信的 Agent CLI 或脚本。Agent 巡检只接收状态摘要和主机信号，不读取配置中的密钥，提示词明确禁止自动修复；
- 不包含 Web 服务，因此没有内置登录/会话体系；如果自行加状态页，请放在内网或反向代理认证之后。

## 发布前自查

维护者发布前请执行 [`docs/open-source-release-checklist.md`](docs/open-source-release-checklist.md)，并在本地运行 `bash tests/smoke.sh`、`bash tests/agent-patrol-smoke.sh` 与 `gitleaks detect --source . --verbose --redact`。