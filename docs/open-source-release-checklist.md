# 开源发布检查清单

这份清单用于每次公开发布前自查，尤其是把内部脚本抽成开源版本时。

## 1. 代码脱敏

- [ ] 全文搜索真实公网 IP、内网 IP、主机名；
- [ ] 搜索真实域名（包括截图、示例配置、注释）；
- [ ] 搜索品牌名、内部项目名、工单号、人名、邮箱；
- [ ] 检查示例配置只使用 `example.com`、`TEST-NET` 地址（`203.0.113.0/24`、`198.51.100.0/24`）或私有文档地址；
- [ ] 检查 logger 输出、错误提示、注释中没有生产路径或内部系统名称；
- [ ] 确认没有从内部仓库带过来的旧 Git 历史。

推荐命令：

```bash
grep -RInE '([0-9]{1,3}\.){3}[0-9]{1,3}|\.cn\b|\.com\b' . \
  --exclude-dir=.git --exclude=LICENSE | head -100
```

人工确认命中的 `example.com` / `localhost` / 公共依赖域名是否可公开。

## 2. 密钥与敏感数据

- [ ] 仓库内没有 `cronowl.env` / `site.conf` / `*.pem` / `id_*` / `*_ed25519`；
- [ ] 没有 `wecom_token.json`、状态文件、日志、数据库备份；
- [ ] 没有企微 `CorpID`、`AgentID`、`Secret`、Webhook URL；
- [ ] 没有云厂商 AK/SK、COS 密钥、证书私钥；
- [ ] 运行过 `gitleaks detect --source . --verbose --redact` 且无告警；
- [ ] `.gitignore` 覆盖本地配置、状态、日志、密钥；
- [ ] 如果任何真实密钥曾经进入过远端仓库或截图，先轮换再发布。

## 3. 许可证与版权

- [ ] `LICENSE` 为 Apache-2.0 全文；
- [ ] README 写明许可证；
- [ ] 确认版权归属清晰（公司项目需确认有权以该许可证开源）；
- [ ] 没有未授权复制的外部代码；如复制了片段，在 `THIRD_PARTY_NOTICES.md` 标注；
- [ ] 只调用外部二进制（curl/Trivy/restic 等）不构成对其代码的再分发，但安装文档不要暗示官方背书。

## 4. 文档

- [ ] README 说清楚“是什么、不是什么、适用边界”；
- [ ] 有架构图、快速开始、配置说明、告警样例；
- [ ] 有 `SECURITY.md`（私下报告漏洞方式）；
- [ ] 有 `CONTRIBUTING.md` 和 issue 模板；
- [ ] 静态演示页使用虚构数据，不含真实主机信息；
- [ ] 截图前检查浏览器地址栏、终端提示符、日志中的 IP/域名。

## 5. CI 与仓库设置

- [ ] GitHub Actions 执行 `bash -n`、ShellCheck、冒烟测试；
- [ ] CI 或 pre-commit 执行 gitleaks；
- [ ] 开启 GitHub Secret Scanning / Push Protection；
- [ ] `main` 分支开启保护，禁止强推；
- [ ] 仅维护者拥有发布 / 合并权限；
- [ ] 首个 tag 使用语义化版本，如 `v0.1.0`；
- [ ] Release Notes 标注“从生产实践抽取，先在小范围验证”。

## 6. 发布后

- [ ] 观察 issue 与安全报告渠道；
- [ ] 不把真实用户配置贴到公开 issue；
- [ ] 每月检查一次依赖安装说明是否仍有效；
- [ ] 如发现泄漏：立即撤销密钥，评估是否需要清理历史。