<p align="center">
  <img src="assets/banner.svg" alt="CronOwl — 每个 cron 节拍，都替小团队睁着眼" width="100%">
</p>

<p align="center">
  <a href="https://github.com/wilhelmwang/cronowl/actions/workflows/ci.yml"><img src="https://github.com/wilhelmwang/cronowl/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-35d39a?style=flat-square" alt="License: Apache-2.0"></a>
  <img src="https://img.shields.io/badge/version-v0.1.0-66b3ff?style=flat-square" alt="Version: v0.1.0">
  <img src="https://img.shields.io/badge/agent-none-f4b860?style=flat-square" alt="Agentless">
  <img src="https://img.shields.io/badge/daemon-none-8b9bb4?style=flat-square" alt="No daemon">
  <img src="https://img.shields.io/badge/shell-bash-4eaa25?style=flat-square" alt="Bash">
</p>

# CronOwl

> **每个 cron 节拍，都替小团队睁着眼。**

**轻量、无 Agent、cron 驱动的自托管运维监控与告警工具集。**  
它不造监控平台，只解决小团队最容易被拖垮的几件事：**网站挂了、证书过期了、备份停了、任务失败了、镜像漏洞不知道先修哪个。**

CronOwl 面向没有专职 SRE、也不想维护一整套 Prometheus + Grafana + Alertmanager 的 1–10 台云主机团队。它只有可读可改的 Shell 脚本和本地 JSON 状态文件：用 cron 定时巡检，把“需要人处理”的结果推送到企业微信 / 飞书 / 钉钉 / Webhook。

> 当前版本：`v0.1.0`，从真实的双机生产运维体系抽取、脱敏和重构而成。它不是“大而全监控平台”，而是一套小而完整、故障链短、今天就能用起来的运维告警参考实现。

---

## ✨ 为什么是 CronOwl

如果你也经历过这些时刻，CronOwl 就是为你准备的：

- 凌晨三点网站挂了，监控却没有任何声音——因为监控和服务挤在同一台机器上；
- 证书只剩三天有效期，才发现自动续期早就静默失败；
- 备份任务每天“正常退出”，真正恢复时才发现最新文件停在两周前；
- Trivy 每周推来 1000+ 条漏洞，没人看得完，最后一条也不处理；
- 想上的监控平台，部署成本比业务本身还高。

CronOwl 的做法很朴素：**用 cron 跑小而专注的 Shell 检查，把状态落到本地 JSON，只在需要人行动时说话。**

<p align="center">
  <img src="assets/architecture.svg" alt="CronOwl 架构与数据流：cron → checks → lib → JSON 状态 / 告警通道" width="100%">
</p>

### 六个核心亮点

- 🪶 **极简到近乎“无架构”**  
  无 Agent、无常驻进程、无数据库、无新增监听端口。只依赖 `bash`、`cron`、`curl`、`jq`、`openssl`、`python3` 等基础工具；几台云主机的小团队，把 `lib/`、`checks/`、`digest/` 拷过去、配好 cron 就能跑。
- 📣 **告警说人话，也给出下一步**  
  每条告警都尽量回答四个问题：**哪里、什么时候、发生了什么、怎么办**。失败有结论，恢复有通知，不把“CPU 曲线图”甩给值班人自行体会。
- 🔇 **降噪内建，不靠人肉过滤**  
  冷却时间、连续失败阈值、首次基线、状态比对、28 天月度待办……这些“让人不厌烦”的规则写进脚本，而不是写在值班表里。
- 🛡️ **不只盯 HTTP 存活**  
  内置 5 类高频检查：HTTP 探活、TLS 证书、备份时效与 gzip 完整性、对端主机互监、容器镜像漏洞周检；再加一个万能 cron 任务包装器和一页式日报。
- 🧪 **默认安全、可演练、可审计**  
  安装脚本默认 dry-run、不自动改 crontab；检查默认只读、不自动重启业务；支持 `DRY=1` 与 `ALERT_DRY_RUN=1`，可以拿测试配置跑完整个链路，不必拿生产群做实验。
- 🧬 **来自真实双机生产，而不是 demo 拼盘**  
  双机反向探活、企微 access token 缓存与失效重试、备份文件完整性校验、Trivy 去重口径和跨周状态对比，都是在真实故障场景里打磨出来的约束。

---

## 🖥️ 效果预览

<p align="center">
  <a href="examples/static-demo/index.html"><img src="assets/static-demo.png" alt="CronOwl 静态演示页" width="100%"></a>
</p>

<p align="center"><sub>静态演示页（所有主机名、数值均为虚构示例）· 直接打开 <code>examples/static-demo/index.html</code> 查看</sub></p>

这也是 v0.1 的设计选择：**展示效果不等于要引入一个常驻 Web 服务**。静态演示页是一个零依赖 HTML，用于 README / GitHub Pages 展示；如果你未来需要真实状态页，建议用 cron 定时生成静态 HTML，或交给 Grafana 接指标，而不是把轻量脚本改造成 Web 平台。

---

## 🧩 包含的模块

| 模块 | 解决什么问题 | 关键行为 | 建议频率 |
|---|---|---|---|
| [`checks/http-probe.sh`](checks/http-probe.sh) | 站点 / API 打不开、状态码不对、响应变慢 | 多目标状态码和耗时检查；超时 8s；失败告警、恢复通知 | 每 1–5 分钟 |
| [`checks/cert-check.sh`](checks/cert-check.sh) | 证书过期、握手失败 | `openssl` 握手与剩余天数检查；默认提前 21 天 WARN、7 天 FAIL | 每日 08:10 |
| [`checks/backup-freshness.sh`](checks/backup-freshness.sh) | 备份断更、文件损坏 | 找最新备份文件，检查年龄 + 可选 `gzip -t` 完整性 | 每 10–30 分钟 |
| [`checks/peer-watch.sh`](checks/peer-watch.sh) | 本机挂了谁来发现？ | 反向探测对端主机；连续 N 次失败才告警，恢复后通知 | 每 2 分钟 |
| [`checks/trivy-scan.sh`](checks/trivy-scan.sh) | 容器镜像漏洞太多，不知道先修哪个 | 周检在跑镜像；唯一 CVE 去重、可修复/无补丁/闭源/已接受分类、仅提醒新增可修复项 | 每周日 |
| [`lib/run-and-alert.sh`](lib/run-and-alert.sh) | 已有备份/清理脚本静默失败 | 给任意 cron 任务套失败告警：任务名、退出码、输出尾部，30 分钟抑制 | 按任务 |
| [`lib/alert.sh`](lib/alert.sh) | 告警渠道各不相同 | 统一出口：企微自建应用 / 群机器人 / 飞书 / 钉钉 / 通用 Webhook | 被各检查调用 |
| [`digest/daily.sh`](digest/daily.sh) | 每天想快速知道整体状态 | 汇总 HTTP / 证书 / 备份 / 对端状态成一篇日报，可推送 | 09:00 / 21:00 |

### 目录结构

```text
cronowl/
├── assets/                  # README 横幅、架构图、演示页截图
├── checks/                  # 五类检查脚本，一个检查只做一件事
├── config/
│   ├── cronowl.env.example  # 主配置模板：主机名、通道、状态目录
│   └── site.example.conf    # 站点配置模板：HTTP / 证书 / 备份 / 对端目标
├── digest/daily.sh          # 每日状态汇总
├── docs/
│   ├── architecture.md      # 架构与状态模型
│   ├── alert-catalog.md     # 告警目录与样例
│   ├── runbook.md           # 日常操作与排障手册
│   ├── roadmap.md           # 版本规划
│   └── open-source-release-checklist.md
├── examples/
│   ├── static-demo/         # 零依赖静态演示页（虚构数据）
│   └── two-host/            # 入口机 + 业务机双机示例
├── lib/
│   ├── common.sh            # 配置、日志、冷却、JSON 状态
│   ├── alert.sh             # 统一告警出口
│   └── run-and-alert.sh     # cron 任务失败包装器
├── tests/smoke.sh           # 冒烟测试（本地 HTTP server + dry-run）
├── install.sh               # 默认 dry-run 的安全安装脚本
└── VERSION                  # 当前版本：0.1.0
```

---

## ⚙️ 核心设计

### 1. 一个检查只做一件事

```text
读配置 → 探测 → 写状态 → 必要时告警 → 返回退出码
```

- 每个检查独立运行、独立排障，不共享内存、不依赖守护进程；
- 检查脚本只读系统状态和网络，不修改业务配置、不自动重启服务；
- 失败时返回非 0 退出码，cron / 上层任务可以继续观测。

### 2. 状态与代码分离

默认路径：

| 类型 | 路径 | 说明 |
|---|---|---|
| 程序 | `/opt/cronowl` | 脚本与文档 |
| 主配置 | `/etc/cronowl/cronowl.env` | 主机名、角色、告警通道、状态路径 |
| 站点配置 | `/etc/cronowl/site.conf` | HTTP / 证书 / 备份 / 对端目标 |
| 状态 | `/var/lib/cronowl/` | 每次检查的 JSON 结果、冷却文件、Trivy 状态和报告 |
| 日志 | `/var/log/cronowl.log` | 追加式运行日志 |

配置文件权限应保持 `600`、属主 `root`。状态目录可以随时删除做“重置基线”：下一次检查会重新生成状态，**不会把历史问题当成新告警**（Trivy 会按首次基线处理）。

### 3. 告警路径短，且可演练

```text
检查脚本 → cooldown 判断 → lib/alert.sh → 企微 / 飞书 / 钉钉 / Webhook
```

- `lib/alert.sh` 支持企业微信自建应用（带 token 缓存 + 失效重试）和多种群机器人 Webhook；
- 未配置任何通道，或设置 `ALERT_DRY_RUN=1` 时，只打印、不发送；
- `checks/trivy-scan.sh` 额外支持 `DRY=1`：照常扫描并生成报告，但不发送、不推进状态；
- 告警正文自动限制在 1800 字符以内，避免超过聊天平台限制。

---

## 🔬 深度亮点：Trivy 漏洞降噪

“每周镜像漏洞体检”是 CronOwl 最值得展开讲的一块，因为它来自一个真实痛点：

> 每周一打开 Trivy 报告：8 个镜像、50 个严重、900+ 个高危；同一 CVE 在多个包、多个路径重复出现；大部分暂无修复版本；真正需要这周处理的，可能只有几条。

CronOwl 的 `checks/trivy-scan.sh` 不按原始告警条数催人，而是按 **“新增 + 可修复 + 严重优先”** 给出可执行清单：

| 处理方式 | 分类 | 是否每周催办 |
|---|---|---|
| 1 | **可修复**：Trivy 给出了 `FixedVersion`，且不属于闭源/已接受项 | 仅新增时告警；其余按需处理 |
| 2 | **暂无补丁**：没有 `FixedVersion` | 只进入观察区，不单独告警 |
| 3 | **闭源镜像**：匹配 `TRIVY_CLOSED_PATTERNS` | 不逐条催办，跟随官方镜像更新 |
| 4 | **已接受观察**：通过 `TRIVY_ACCEPTED_CVES` 显式接受的风险 | 记录在案，不重复提醒 |

**降噪规则：**

- **唯一 CVE 去重**：统计口径按「镜像 + 唯一 CVE」，不再把同一 CVE 的多行重复记录当成多个问题；
- **严重优先**：先列出可修复严重漏洞，再汇总可修复高危；
- **只提醒新增可修复项**：本周没有新增可修复漏洞时，通常静默，不打扰值班人；
- **首次运行只建基线**：第一次运行说明当前存量，之后只看变化；
- **28 天月度待办**：存量里仍有可修复项且连续 28 天没提醒过，才会汇总提醒一次；
- **跨周状态对比**：按 `仓库|CVE|包` 记录；镜像升级后旧漏洞不会重复算“新增”；
- **扫描失败单独告警**：镜像扫失败时保留上周状态，避免下周被误判为“新增”；全部失败、部分失败都会明确说明；
- **报告可读**：告警只给 Top 镜像和重点包（`包名→修复版本`），完整明细写入 `<state>/trivy-report-latest.txt`，并在 `<state>/trivy-reports/` 按日期归档。

**告警长这样：**

```text
【CronOwl 告警】容器镜像周检：发现新增可修复漏洞
- 哪里：app-01.example.com（app）
- 什么时候：2026-12-20 04:00:16
- 本周新增可修复：严重 0 / 高危 2（按镜像去重唯一 CVE）
- 当前待处理可修复：严重 1 / 高危 8；本周已消除 3 项
- 先处理（有修复版本，优先严重）：
  1. postgres:16-alpine：可修复严重 1 / 高危 3；重点包：stdlib→1.24.13
- 无需单独处理：暂无补丁 严重 2 / 高危 11（仅观察）；闭源镜像 严重 1 / 高危 6（跟随官方镜像更新）
- 完整报告：/var/lib/cronowl/trivy-report-latest.txt
- 说明：相同问题约 28 天内不重复催；先内网验证再切流量，不自动改配置。
```

相关配置项：

```bash
TRIVY_BIN="trivy"
TRIVY_CACHE_DIR="/var/lib/trivy"
TRIVY_DB_REPOSITORY="mirror.example.internal/aquasec/trivy-db:2"  # 可选，内网镜像
TRIVY_ACCEPTED_CVES=""            # 已评估接受观察的 CVE，逗号分隔
TRIVY_CLOSED_PATTERNS="vendor-closed/"  # 闭源/第三方镜像匹配关键字
TRIVY_REPORT="/var/lib/cronowl/trivy-report-latest.txt"
TRIVY_ARCHIVE_DIR="/var/lib/cronowl/trivy-reports"
```

演练方式：

```bash
# 只扫描并打印告警预览，不发送、不更新报告/状态
DRY=1 OWL_CONFIG=/etc/cronowl/cronowl.env bash /opt/cronowl/checks/trivy-scan.sh

# 验证告警通道（不推进状态）
TEST_MODE=1 OWL_CONFIG=/etc/cronowl/cronowl.env bash /opt/cronowl/checks/trivy-scan.sh
```

---

## 🚀 快速开始

### 1. 依赖

Debian / Ubuntu：

```bash
sudo apt-get update
sudo apt-get install -y bash curl jq openssl python3 gzip coreutils util-linux
```

如需启用 Trivy 周检，另需安装 Docker 与 [Trivy](https://trivy.dev/)：

```bash
sudo apt-get install -y docker.io
# 安装 trivy 后确认
trivy --version
```

> 脚本使用 GNU 工具链（`date -d`、`stat -c`、`gzip -t`、`flock` 等），推荐 Debian / Ubuntu 等 Linux 发行版。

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

安装脚本**不会自动修改 crontab**，只会在最后打印建议的 cron 行，方便先审核。  
安装内容：复制 `lib/`、`checks/`、`digest/` 到 `/opt/cronowl`，创建 `/etc/cronowl` 与 `/var/lib/cronowl`，仅在配置文件不存在时复制模板并设置 `600` 权限。

### 3. 配置

```bash
sudo chmod 600 /etc/cronowl/cronowl.env /etc/cronowl/site.conf
sudo vi /etc/cronowl/cronowl.env    # 主机名、角色、告警通道
sudo vi /etc/cronowl/site.conf      # HTTP / 证书 / 备份 / 对端目标
```

`cronowl.env` 至少配置以下告警通道二选一：

- **企业微信自建应用**：`WECOM_CORPID`、`WECOM_SECRET`、`WECOM_AGENTID`
- **群机器人 Webhook**：`ALERT_WEBHOOK`（企业微信 / 飞书 / 钉钉 / 通用 Webhook）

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

给已有备份 / 清理脚本套上失败告警：

```cron
5 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env \
  /opt/cronowl/lib/run-and-alert.sh db-dump /opt/backups/dump-db.sh >> /var/log/backup.log 2>&1
```

> `OWL_CONFIG` 默认为 `/etc/cronowl/cronowl.env`，如果使用默认路径可以省略；显式写出便于多实例或多环境部署。

---

## 🛠️ 配置说明

### `config/cronowl.env`

| 变量 | 说明 |
|---|---|
| `OWL_CONFIG` | 主配置文件路径，默认 `/etc/cronowl/cronowl.env` |
| `OWL_SITE_CONFIG` | 站点配置文件路径，默认与主配置同目录的 `site.conf` |
| `OWL_STATE_DIR` | 运行状态目录，默认 `/var/lib/cronowl` |
| `OWL_LOG` | 日志文件，默认 `/var/log/cronowl.log` |
| `OWL_HOST_NAME` | 人类可读主机名，会出现在告警里 |
| `OWL_ROLE` | 角色：`edge` / `app` / `standalone` |
| `WECOM_CORPID` / `WECOM_SECRET` / `WECOM_AGENTID` | 企业微信自建应用 |
| `WECOM_TOUSER` | 接收人，默认 `@all` |
| `ALERT_WEBHOOK` | 企业微信群机器人 / 飞书 / 钉钉 / 通用 Webhook |
| `ALERT_DRY_RUN` | 设为 `1` 时强制只打印，不发送 |

### `config/site.conf`

```bash
# HTTP_TARGETS: name|url|expect_code|warn_seconds
HTTP_TARGETS="
frontend|https://www.example.com/|200|1.5
api|https://api.example.com/status|200|1.5
"

# CERT_TARGETS: domain|port|warn_days|fail_days
CERT_TARGETS="
www.example.com|443|21|7
api.example.com|443|21|7
"

# BACKUP_TARGETS: name|glob|warn_minutes|fail_minutes|check_gzip(0/1)
BACKUP_TARGETS="
db-dump|/var/backups/app/db-*.sql.gz|90|120|1
config|/var/backups/app/config-*.tar.gz|90|120|1
"

# 对端互监（两台主机各自运行 peer-watch，互相探测）
PEER_NAME="app-01.example.com"
PEER_URL="http://10.0.0.20:8080/"
PEER_EXPECT_CODE="200"
PEER_STREAK_N="3"
PEER_RENOTIFY="1800"

# 可选：cron 任务失败抑制时间（秒）
OWL_TASK_COOLDOWN="1800"
```

> `site.conf` 是受信任的 Shell 文件；请只让 root 可写，不要放入不受信任的输入。

---

## 🔔 告警与降噪规则

| 场景 | 行为 |
|---|---|
| HTTP 检查 | 状态码不符或超时 → `FAIL` 并告警（900 秒冷却）；响应时间超过 `warn_seconds` → 仅标记 `WARN`；`FAIL → PASS` 自动发恢复通知 |
| 证书检查 | 握手/解析失败，或剩余天数低于 `fail_days` → `FAIL` 告警（3600 秒冷却）；低于 `warn_days` → `WARN`；无单独恢复通知 |
| 备份检查 | 找不到文件、gzip 校验失败，或年龄超过 `fail_minutes` → `FAIL` 告警（1800 秒冷却）；超过 `warn_minutes` → `WARN` |
| 对端互监 | 连续 `PEER_STREAK_N` 次失败才告警；持续失败每 `PEER_RENOTIFY` 秒重提醒；恢复后发恢复通知 |
| 定时任务包装 | 任务退出码非 0 → 告警带上任务名、退出码和最后 12 行/800 字符输出；同名任务 `OWL_TASK_COOLDOWN` 秒内不重复提醒 |
| Trivy 周检 | 首次基线（有可修复项时）、新增可修复漏洞、扫描失败/部分失败、≥28 天月度待办；无新增可修复项时静默 |
| 每日汇总 | 默认打印并追加历史日志；`--send` 推送日报 |

### 告警样例

**HTTP 探活失败：**

```text
【CronOwl 告警】HTTP 探活失败
- 主机：edge-01.example.com（edge）
- 时间：2026-12-20 09:05:01
- 失败项：api
- 详情：api code=timeout
- 处理：检查服务进程、反向代理和上游健康；恢复后会自动记录恢复。
```

**定时任务失败：**

```text
【CronOwl 告警】定时任务失败
- 主机：app-01.example.com（app）
- 任务：db-dump
- 退出码：1
- 时间：2026-12-20 09:05:03
- 输出尾部：
...任务输出...
- 处理：登录主机查看任务日志后重跑；同名任务 1800 秒内不重复提醒。
```

更多告警样例见 [`docs/alert-catalog.md`](docs/alert-catalog.md)。

---

## 🔐 安全说明

- **不要把 `cronowl.env`、`site.conf`、状态文件、日志提交到 Git**；仓库的 `.gitignore` 已排除本地配置、密钥、日志与状态目录。
- 配置文件由 root 所有并设为 `600`；脚本不会把密钥写到命令行参数。
- 告警脚本会通过 `curl` 访问外部告警 API，请保护 Webhook 与企微 Secret；企微 token 缓存在状态目录中，权限为 `600`。
- 所有检查默认只读；安装脚本默认 dry-run；不自动修改 crontab；不自动重启业务。
- 不包含 Web 服务，也没有内置监听端口。
- 发现漏洞请按 [`SECURITY.md`](SECURITY.md) 私下报告，不要公开提 Issue 附带真实密钥或生产地址。

---

## 🎯 适用范围与限制

**适合：**

- 1–10 台 Linux 主机的小团队；
- 使用企业微信 / 飞书 / 钉钉接收告警；
- 希望“今天就能用起来”，能读懂和修改 Shell 脚本；
- 需要把备份、证书、对端存活、定时任务和镜像漏洞纳入监控，但不想维护重型平台。

**不适合：**

- 需要多租户、RBAC、复杂告警路由的大型组织；
- 需要长期指标存储、趋势分析、容量预测的场景（建议接 Prometheus + Grafana）；
- 期望自动修复、自动重启业务的服务编排场景；
- 完全不想读脚本、只想点鼠标的产品化用户。

---

## 🗺️ Roadmap

- [x] v0.1：HTTP 探活、证书、备份、对端互监、任务包装、日报、Trivy 降噪、静态演示页
- [ ] v0.2：SSH 爆破 / 新来源登录、AIDE 关键文件完整性、WAF 攻击日志聚合、云厂商告警回调转人话、官方镜像 digest 变化巡检
- [ ] v0.3：Prometheus 文本指标 / JSON 导出、更多通知渠道（Slack / Telegram / PagerDuty）、配置校验工具
- 详细的“不做什么”与版本边界见 [`docs/roadmap.md`](docs/roadmap.md)

---

## 🤝 参与贡献

见 [`CONTRIBUTING.md`](CONTRIBUTING.md)。欢迎提交新的检查插件、云厂商/IM 适配器和文档改进；提交前请先读 [`docs/open-source-release-checklist.md`](docs/open-source-release-checklist.md)，确保没有带入真实密钥、域名或主机信息。

## 📄 许可证

[Apache-2.0](LICENSE)。Copyright 2026 CronOwl Contributors.

> 项目最初来自一个真实双机生产环境的运维实践，感谢所有在生产环境里踩过的坑。
>
> 如果 CronOwl 帮你少看了几条无用告警，欢迎点个 **Star**，也欢迎把它带到你的小团队里。