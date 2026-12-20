# CronOwl

> 每个 cron 节拍，都替小团队睁着眼。

**轻量、无 Agent、cron 驱动的自托管运维监控与告警工具集。**

CronOwl 面向没有专职 SRE、也不想维护一整套 Prometheus + Grafana + Alertmanager 的小团队。它只有 Shell 脚本和本地 JSON 状态文件：用 cron 定时巡检，把“需要人处理”的结果推送到企业微信 / 飞书 / 钉钉 / Webhook。

> 当前版本：`v0.1.0`（从真实的双机生产运维体系抽取、脱敏和重构而成）。它不是“大而全监控平台”，而是一套小而完整、故障链短的运维告警参考实现。

---

## 为什么做这个项目

很多小团队的真实情况是：

- 只有 1–10 台云主机，不想再部署一套重型监控服务；
- 告警渠道是企微/飞书/钉钉，不需要再从零写通知网关；
- 真正让人睡不着的不是 CPU 曲线，而是：**网站挂了、证书过期了、备份停了、任务失败了、镜像漏洞不知道先修哪个**；
- 告警太少会漏，告警太多没人看。

CronOwl 把这些问题做成了一组可以直接读、直接改的脚本，并加入了几条在生产里很关键的工程约束：

- **无 Agent、无常驻进程**：只依赖 `bash`、`cron`、`curl`、`jq`、`openssl` 等基础工具；
- **只读检查**：不自动重启服务、不自动改配置、不自动修漏洞；
- **告警说人话**：包含“哪里、什么时候、发生了什么、怎么办”；
- **降噪内建**：首次运行只建基线、冷却时间、连续失败阈值、新增变更才提醒；
- **可演练**：支持 `DRY=1` 只打印不发送，避免拿生产群做实验。

---

## 包含的检查

### v0.1 核心

| 模块 | 作用 | 默认频率建议 |
|---|---|---|
| `checks/http-probe.sh` | 多目标 HTTP 状态码 + 响应时间阈值检查，失败告警、恢复通知 | 每 1–5 分钟 |
| `checks/cert-check.sh` | TLS 证书握手与剩余天数检查，提前预警 | 每日 08:10 |
| `checks/backup-freshness.sh` | 备份文件年龄 + gzip 完整性检查 | 每 10–30 分钟 |
| `checks/peer-watch.sh` | 反向探测对端主机；连续 N 次失败才告警，30 分钟重提醒 | 每 2 分钟 |
| `checks/trivy-scan.sh` | 每周容器镜像漏洞体检：按唯一 CVE 去重、区分可修复/无补丁/闭源/已接受，仅提醒新增可修复项 | 每周日 |
| `lib/alert.sh` | 统一告警出口：企微自建应用 / 群机器人 / 飞书 / 钉钉 / 通用 Webhook | 被各检查调用 |
| `lib/run-and-alert.sh` | 给只写日志的定时任务加失败告警，同名任务 30 分钟抑制 | 被 cron 调用 |
| `digest/daily.sh` | 汇总本机状态文件成一篇日报，可推送 | 每日 09:00 / 21:00 |

### Roadmap（v0.2+）

- SSH 爆破与新来源登录监控；
- AIDE 关键文件完整性校验；
- WAF 攻击日志聚合；
- 云厂商监控告警回调翻译（腾讯云等）；
- 官方镜像 digest 变化巡检；
- 可选静态只读状态页（不引入常驻 Web 服务）。

---

## 架构

```mermaid
flowchart LR
    cron[cron] --> checks[checks/*.sh]
    checks --> state[(本地 JSON 状态)]
    checks --> common[lib/common.sh]
    checks --> alert[lib/alert.sh]
    alert --> wecom[企业微信]
    alert --> webhook[飞书 / 钉钉 / Webhook]
    state --> digest[digest/daily.sh]
    digest --> alert
    peer[对端主机 peer-watch] -.反向探测.-> checks
```

设计原则：

1. **一个检查只做一件事**：读配置 → 探测 → 写状态 → 必要时告警；
2. **状态与代码分离**：状态目录默认 `/var/lib/cronowl`，可在测试时指向临时目录；
3. **凭据只放环境配置**：不进仓库、不进命令行参数；配置文件权限保持 `600`；
4. **不自动处置**：所有建议都交给值班人确认，避免监控系统本身成为故障源；
5. **只保留有价值的告警**：每条告警都要能回答“值班人现在该做什么”。

---

## 快速开始

### 1. 依赖

Debian / Ubuntu：

```bash
sudo apt-get update
sudo apt-get install -y bash curl jq openssl python3 gzip coreutils util-linux
```

如需启用 `checks/trivy-scan.sh`，另需安装 [Trivy](https://trivy.dev/) 和 Docker：

```bash
# 示例：具体安装方式以 Trivy 官方文档为准
sudo apt-get install -y docker.io
# 安装 trivy 后确认
trivy --version
```

### 2. 获取代码并安装

```bash
git clone https://github.com/wilhelmwang/cronowl.git cronowl
cd cronowl
chmod +x lib/*.sh checks/*.sh digest/*.sh install.sh tests/*.sh

# 默认只打印安装计划，不改系统
./install.sh

# 确认后安装到 /opt/cronowl，并生成 /etc/cronowl 配置模板
sudo ./install.sh --apply
```

安装脚本**不会自动修改 crontab**，只会在最后打印建议的 cron 行，方便你先审核。

### 3. 配置

```bash
sudo chmod 600 /etc/cronowl/cronowl.env /etc/cronowl/site.conf
sudo vi /etc/cronowl/cronowl.env   # 主机名、告警通道
sudo vi /etc/cronowl/site.conf     # HTTP / 证书 / 备份 / 对端目标
```

`cronowl.env` 至少配置以下二选一：

- **企业微信自建应用**：`WECOM_CORPID`、`WECOM_SECRET`、`WECOM_AGENTID`
- **群机器人 Webhook**：`ALERT_WEBHOOK`

不配置任何通道时，告警会打印到标准输出（dry-run），不会发送到外部。

### 4. 演练

```bash
# 统一告警出口自测（默认不会真的发，除非配置了通道）
ALERT_DRY_RUN=1 /opt/cronowl/lib/alert.sh --test "hello cronowl"

# 只跑 HTTP 检查
OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/http-probe.sh

# 强制 dry-run：只打印告警，不发送、不推进状态
ALERT_DRY_RUN=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/http-probe.sh
```

### 5. 配置 cron

```cron
*/5 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/http-probe.sh >/dev/null 2>&1
10 8 * * *  OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/cert-check.sh >/dev/null 2>&1
*/10 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/backup-freshness.sh >/dev/null 2>&1
*/2 * * * *  OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/peer-watch.sh >/dev/null 2>&1
0 9,21 * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/digest/daily.sh --send >/dev/null 2>&1
```

Trivy 周扫示例（按需启用）：

```cron
0 4 * * 0 OWL_CONFIG=/etc/cronowl/cronowl.env \
  TRIVY_DB_REPOSITORY=mirror.example.internal/aquasec/trivy-db:2 \
  /opt/cronowl/checks/trivy-scan.sh >/dev/null 2>&1
```

给已有备份脚本套上失败告警：

```cron
5 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env \
  /opt/cronowl/lib/run-and-alert.sh db-dump /opt/backups/dump-db.sh >> /var/log/backup.log 2>&1
```

---

## 静态演示页

仓库附带一个不依赖运行服务的静态演示页，方便在 README 或 GitHub Pages 里展示效果：

- 直接打开 [`examples/static-demo/index.html`](examples/static-demo/index.html)
- 页面数据为虚构示例，不包含任何真实主机信息

这是刻意的设计：**展示效果不等于要引入一个常驻 Web 服务**。如果你后续需要真实状态页，建议用 cron 生成静态 HTML，而不是把监控脚本改造成 Web 应用。

---

## 配置说明

### `config/cronowl.env`

| 变量 | 说明 |
|---|---|
| `OWL_HOST_NAME` | 人类可读主机名，会出现在告警里 |
| `OWL_ROLE` | 角色：`edge` / `app` / `standalone` |
| `OWL_STATE_DIR` | 运行状态目录，默认 `/var/lib/cronowl` |
| `OWL_LOG` | 日志文件，默认 `/var/log/cronowl.log` |
| `WECOM_CORPID` / `WECOM_SECRET` / `WECOM_AGENTID` | 企业微信自建应用 |
| `WECOM_TOUSER` | 接收人，默认 `@all` |
| `ALERT_WEBHOOK` | 企业微信群机器人 / 飞书 / 钉钉 Webhook |
| `ALERT_DRY_RUN` | 设为 `1` 时强制只打印，不发送 |

### `config/site.conf`

`HTTP_TARGETS`（每行一个目标）：

```text
name|url|expect_code|warn_seconds
api|https://api.example.com/status|200|1.5
```

`CERT_TARGETS`：

```text
domain|port|warn_days|fail_days
api.example.com|443|21|7
```

`BACKUP_TARGETS`：

```text
name|glob|warn_minutes|fail_minutes|check_gzip
db-dump|/var/backups/app/db-*.sql.gz|90|120|1
```

`peer-watch.sh`：

```bash
PEER_NAME="app-01.example.com"
PEER_URL="http://10.0.0.20:8080/"
PEER_EXPECT_CODE="200"
PEER_STREAK_N="3"
PEER_RENOTIFY="1800"
```

Trivy 降噪相关（可选）：

```bash
TRIVY_BIN="trivy"
TRIVY_CACHE_DIR="/var/lib/trivy"
TRIVY_DB_REPOSITORY="mirror.example.internal/aquasec/trivy-db:2"
# 已评估接受观察的 CVE，逗号分隔
TRIVY_ACCEPTED_CVES=""
# 闭源/第三方镜像匹配关键字，逗号分隔；这些镜像不逐条催办，只随官方更新
TRIVY_CLOSED_PATTERNS="vendor-closed/"
```

---

## 告警降噪规则

| 场景 | 行为 |
|---|---|
| 首次运行 | 写基线，不把历史问题当新告警 |
| HTTP / 证书 / 备份失败 | 发送一次，冷却期内不重复 |
| 对端主机失败 | 连续 N 次失败才告警，恢复后发恢复通知 |
| 定时任务失败 | `run-and-alert.sh` 统一包装，同名任务 30 分钟抑制 |
| Trivy 周检 | 只对新增“可修复”漏洞、扫描失败、首次基线、≥28 天月度待办推送；无新增不推 |
| 所有检查 | 支持 `ALERT_DRY_RUN=1`，不拿生产群做测试 |

---

## 安全说明

- **不要把 `cronowl.env`、`site.conf`、状态文件、日志提交到 Git**；仓库的 `.gitignore` 已排除常见敏感文件。
- 配置文件由 root 所有并设为 `600`；脚本不会把密钥写到命令行参数。
- 所有检查默认只读；安装脚本默认 `DRY-RUN`；不自动修改 crontab。
- 发现漏洞请按 [`SECURITY.md`](SECURITY.md) 私下报告，不要公开提 Issue 附带真实密钥或生产地址。

---

## 适用范围与限制

**适合：**

- 1–10 台 Linux 主机的小团队；
- 使用企业微信 / 飞书 / 钉钉接收告警；
- 希望“今天就能用起来”，能读懂和修改 Shell 脚本；
- 需要把备份、证书、对端存活纳入监控，但不想维护重型平台。

**不适合：**

- 需要多租户、RBAC、复杂告警路由的大型组织；
- 需要长期指标存储、趋势分析、容量预测的场景（建议接 Prometheus + Grafana）；
- 完全不想读脚本、只想点鼠标的产品化用户。

---

## 参与贡献

见 [`CONTRIBUTING.md`](CONTRIBUTING.md)。欢迎提交新的检查插件、云厂商/IM 适配器和文档改进；提交前请先读 [`docs/open-source-release-checklist.md`](docs/open-source-release-checklist.md)，确保没有带入真实密钥、域名或主机信息。

## 许可证

[Apache-2.0](LICENSE)。Copyright 2026 CronOwl Contributors.

> 项目最初来自一个真实双机生产环境的运维实践，感谢所有在生产环境里踩过的坑。