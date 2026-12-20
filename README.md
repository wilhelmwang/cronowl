<p align="center">
  <img src="assets/banner.svg" alt="CronOwl — 轻量、cron 驱动的服务器监控与告警工具，v0.3 新增 WAF 攻击监测与分诊" width="100%">
</p>

<p align="center">
  <a href="https://github.com/wilhelmwang/cronowl/actions/workflows/ci.yml"><img src="https://github.com/wilhelmwang/cronowl/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-35d39a?style=flat-square" alt="License: Apache-2.0"></a>
  <img src="https://img.shields.io/badge/version-v0.3.0-66b3ff?style=flat-square" alt="Version: v0.3.0">
  <img src="https://img.shields.io/badge/WAF-SafeLine%20triage-35d39a?style=flat-square" alt="WAF: SafeLine attack triage">
  <img src="https://img.shields.io/badge/core-agentless-f4b860?style=flat-square" alt="Core: Agentless">
  <img src="https://img.shields.io/badge/agent%20patrol-optional-9b7bff?style=flat-square" alt="Optional Agent patrol">
  <img src="https://img.shields.io/badge/daemon-none-8b9bb4?style=flat-square" alt="No daemon">
  <img src="https://img.shields.io/badge/shell-bash-4eaa25?style=flat-square" alt="Bash">
</p>

# CronOwl｜轻量、cron 驱动的服务器监控与告警工具

> **每个 cron 节拍，都替小团队睁着眼。**  
> *CronOwl — lightweight, cron-driven server monitoring & alerting for HTTP, TLS certificates, backups, hosts, cron jobs, container images, and SafeLine WAF attack logs. Core checks are agentless; optional Agent patrol arrives in v0.2; read-only WAF attack triage arrives in v0.3.*

**轻量、cron 驱动的自托管运维监控与告警工具集；核心检查无 Agent、无常驻进程，v0.2 起提供可选的 Agent 后台定时巡检，v0.3 新增只读的 SafeLine（雷池）WAF 攻击监测与分诊。**  
它不造监控平台，只解决小团队最容易被拖垮的几件事：**网站挂了、证书过期了、备份停了、任务失败了、镜像漏洞不知道先修哪个、网站天天被扫描却不知道有没有漏拦。**

CronOwl 面向没有专职 SRE、也不想维护一整套 Prometheus + Grafana + Alertmanager 的 1–10 台云主机团队。它只有可读可改的 Shell 脚本和本地 JSON 状态文件：用 cron 定时巡检，把“需要人处理”的结果推送到企业微信 / 飞书 / 钉钉 / Webhook。

> 当前版本：`v0.3.0`。v0.1 的核心检查继续无 Agent、无守护进程；v0.2 新增**可选的 Agent 后台定时巡检**；v0.3 新增**只读的 WAF 攻击日志聚合与分诊**（SafeLine / 雷池适配器），不配置则不启用。

---

## ✨ 为什么是 CronOwl

如果你也经历过这些时刻，CronOwl 就是为你准备的：

- 凌晨三点网站挂了，监控却没有任何声音——因为监控和服务挤在同一台机器上；
- 证书只剩三天有效期，才发现自动续期早就静默失败；
- 备份任务每天“正常退出”，真正恢复时才发现最新文件停在两周前；
- Trivy 每周推来 1000+ 条漏洞，没人看得完，最后一条也不处理；
- WAF 日志里每天都有扫描和攻击，要么全静音，要么把原始日志刷满群，漏没漏拦反而没人看清；
- 想上的监控平台，部署成本比业务本身还高。

CronOwl 的做法很朴素：**用 cron 跑小而专注的 Shell 检查，把状态落到本地 JSON，只在需要人行动时说话。**

<p align="center">
  <img src="assets/architecture.svg" alt="CronOwl 架构与数据流：cron → checks → lib → JSON 状态 / 告警通道" width="100%">
</p>

### 八个核心亮点

- 🪶 **极简到近乎“无架构”**  
  核心检查无 Agent、无常驻进程、无数据库、无新增监听端口。只依赖 `bash`、`cron`、`curl`、`jq`、`openssl`、`python3` 等基础工具；几台云主机的小团队，把 `lib/`、`checks/`、`digest/` 拷过去、配好 cron 就能跑。
- 🗣️ **告警讲人话，固定给下一步**  
  每条告警都回答四个问题：**哪里、什么时候、发生了什么、怎么办**；恢复有通知，技术细节收在“详情”里。真实告警示例就在下面，不把“CPU 曲线图”甩给值班人自行体会。
- 🛡️ **v0.3：WAF 攻击监测与分诊，不是只报“被攻击”**  
  只读接入 SafeLine（雷池）攻击日志：首次只建基线、30 分钟攒批、成功才推进位点；一条告警讲清楚“多少次、拦住/没拦住、谁在打、打哪里”，并按**全拦 / 部分漏拦 / 全没拦**给出不同处理动作。不自动封 IP、不改 WAF 规则。
- 🤖 **v0.2：可选 Agent 后台定时巡检**  
  cron 定时唤起外部 Agent CLI，读取 CronOwl 状态与主机信号，只在发现需要人处理的问题时推一条自然语言巡检结论；`SILENT` 时保持安静，不常驻、不自动改配置，不配置就不启用。
- 🔇 **降噪内建，不靠人肉过滤**  
  冷却时间、连续失败阈值、首次基线、状态比对、28 天月度待办、WAF 静默窗口攒批、Agent 同消息去重……这些“让人不厌烦”的规则写进脚本，而不是写在值班表里。
- 🛰️ **不只盯 HTTP 存活**  
  内置 5 类核心检查：HTTP 探活、TLS 证书、备份时效与 gzip 完整性、对端主机互监、容器镜像漏洞周检；另加 SafeLine WAF 攻击日志聚合与分诊、cron 任务失败包装、一页式日报和可选的 Agent 巡检。
- 🧪 **默认安全、可演练、可审计**  
  安装脚本默认 dry-run、不自动改 crontab；检查默认只读、不自动重启业务；WAF 模块只执行 `SELECT`；支持 `DRY=1` 与 `ALERT_DRY_RUN=1`，可以拿测试配置跑完整个链路，不必拿生产群做实验。
- 🧬 **来自真实双机生产，而不是 demo 拼盘**  
  双机反向探活、企微 access token 缓存与失效重试、备份文件完整性校验、Trivy 去重口径、WAF 攻击攒批与三分支处置、跨周状态对比，都是在真实故障和攻击日志里打磨出来的约束。

---

## 🖥️ 效果预览

<p align="center">
  <a href="examples/static-demo/index.html"><img src="assets/static-demo.png" alt="CronOwl 静态演示页" width="100%"></a>
</p>

<p align="center"><sub>静态演示页（所有主机名、数值均为虚构示例）· 直接打开 <code>examples/static-demo/index.html</code> 查看</sub></p>

这也是 v0.1 以来的设计选择：**展示效果不等于要引入一个常驻 Web 服务**。静态演示页是一个零依赖 HTML，用于 README / GitHub Pages 展示；如果你未来需要真实状态页，建议用 cron 定时生成静态 HTML，或交给 Grafana 接指标，而不是把轻量脚本改造成 Web 平台。

---

## 🧩 包含的模块

| 模块 | 解决什么问题 | 关键行为 | 建议频率 |
|---|---|---|---|
| [`checks/http-probe.sh`](checks/http-probe.sh) | 站点 / API 打不开、状态码不对、响应变慢 | 多目标状态码和耗时检查；超时 8s；失败告警、恢复通知 | 每 1–5 分钟 |
| [`checks/cert-check.sh`](checks/cert-check.sh) | 证书过期、握手失败 | `openssl` 握手与剩余天数检查；默认提前 21 天 WARN、7 天 FAIL | 每日 08:10 |
| [`checks/backup-freshness.sh`](checks/backup-freshness.sh) | 备份断更、文件损坏 | 找最新备份文件，检查年龄 + 可选 `gzip -t` 完整性 | 每 10–30 分钟 |
| [`checks/peer-watch.sh`](checks/peer-watch.sh) | 本机挂了谁来发现？ | 反向探测对端主机；连续 N 次失败才告警，恢复后通知 | 每 2 分钟 |
| [`checks/trivy-scan.sh`](checks/trivy-scan.sh) | 容器镜像漏洞太多，不知道先修哪个 | 周检在跑镜像；唯一 CVE 去重、可修复/无补丁/闭源/已接受分类、仅提醒新增可修复项 | 每周日 |
| [`checks/waf-attack.sh`](checks/waf-attack.sh) | 网站被扫描/攻击，不知道有没有漏拦、要不要处理 | 只读 SafeLine（雷池）攻击日志；首次建基线、30 分钟攒批、全拦/部分漏/全没拦三分支人话建议；成功才推进位点 | 每 5 分钟（SafeLine 入口机） |
| [`lib/run-and-alert.sh`](lib/run-and-alert.sh) | 已有备份/清理脚本静默失败 | 给任意 cron 任务套失败告警：任务名、退出码、输出尾部，30 分钟抑制 | 按任务 |
| [`lib/alert.sh`](lib/alert.sh) | 告警渠道各不相同 | 统一出口：企微自建应用 / 群机器人 / 飞书 / 钉钉 / 通用 Webhook | 被各检查调用 |
| [`digest/daily.sh`](digest/daily.sh) | 每天想快速知道整体状态 | 汇总 HTTP / 证书 / 备份 / 对端 / WAF 攻击 / Agent 巡检状态成一篇日报，可推送 | 09:00 / 21:00 |
| [`agent/patrol.sh`](agent/patrol.sh) | v0.2 可选：让 Agent 在后台定时汇总巡检 | cron 唤起外部 Agent CLI，读状态/主机信号，只推可行动结论；同消息去重，失败单独告警 | 每 30 分钟（可选） |

### 目录结构

```text
cronowl/
├── agent/
│   ├── patrol.sh            # v0.2 可选：Agent 后台定时巡检入口
│   └── patrol-prompt.md     # 巡检提示词：输出 SILENT 或一条“说人话”告警
├── assets/                  # README 横幅、架构图、演示页截图
├── checks/                  # 核心检查 + 可选 WAF 攻击监测，一个检查只做一件事
├── config/
│   ├── cronowl.env.example  # 主配置模板：主机名、通道、状态目录、Agent 巡检、WAF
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
├── tests/
│   ├── smoke.sh             # 核心检查冒烟测试
│   ├── agent-patrol-smoke.sh # Agent 巡检离线冒烟测试
│   └── waf-attack-smoke.sh  # WAF 攻击监测离线冒烟测试
├── install.sh               # 默认 dry-run 的安全安装脚本
└── VERSION                  # 当前版本：0.3.0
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

## 🗣️ 讲人话的告警：真实输出示例

CronOwl 的“说人话”不是加一句客套话，而是固定输出结构：**哪里 / 什么时候 / 发现了什么 / 怎么办**。下面这些消息来自直接运行仓库脚本、开启告警 dry-run 的真实输出（主机名、演练域名与地址已替换为示例值）。

### 出问题时：先给结论，再给下一步

**HTTP 探活失败**

```text
【CronOwl 告警】HTTP 探活失败
- 主机：edge-01.example.com（edge）
- 时间：2026-12-20 21:45:40
- 失败项：api
- 详情：api code=502 expect=200
- 处理：检查服务进程、反向代理和上游健康；恢复后会自动记录恢复。
```

**TLS 证书快到期**

```text
【CronOwl 告警】TLS 证书异常
- 主机：edge-01.example.com（edge）
- 时间：2026-12-20 21:45:55
- 异常域名：localhost
- 详情：localhost remaining=4d (<7d)
- 处理：检查证书链、续期任务和 80/443 验证路径；不要等到最后一天。
```

> `localhost` 是本地演练域名；生产告警会显示你的真实域名与剩余天数。

**备份断更**

```text
【CronOwl 告警】备份异常或过期
- 主机：edge-01.example.com（edge）
- 时间：2026-12-20 21:45:40
- 异常项：db-dump
- 详情：db-dump age=130m (>120m) file=db-20261220.sql.gz
- 处理：检查备份任务日志、磁盘空间和 gzip 完整性；先确认有一份可用备份再清理旧文件。
```

**对端主机失联**

```text
【CronOwl 告警】对端主机探活失败
- 主机：edge-01.example.com（edge）
- 对端：app-01.example.com http://10.0.0.20:8080/
- 时间：2026-12-20 21:45:41
- 已连续失败：3 次（阈值 3）
- 最近结果：app-01.example.com code=000 expect=200
- 处理：先确认对端主机/网络是否整体不可达，再检查入口层和服务进程。
```

**定时任务失败**

```text
【CronOwl 告警】定时任务失败
- 主机：edge-01.example.com（edge）
- 任务：db-dump
- 退出码：1
- 时间：2026-12-20 21:45:41
- 输出尾部：
pg_dump: error: connection to server failed: FATAL: too many connections
- 处理：登录主机查看任务日志后重跑；同名任务 1800 秒内不重复提醒。
```

### 恢复时：告诉你“已经好了”

```text
【CronOwl 恢复】HTTP 探活已恢复
- 主机：edge-01.example.com
- 时间：2026-12-20 21:45:41
- 所有目标恢复正常。
```

```text
【CronOwl 恢复】对端主机已恢复
- 主机：edge-01.example.com
- 对端：app-01.example.com http://10.0.0.20:8080/
- 时间：2026-12-20 21:45:41
- 结果：app-01.example.com code=200 t=0.004s
```

### 每天一页：整体状态一眼看完

```text
【CronOwl 日报】2026-12-20
主机：edge-01.example.com（edge）
整体：FAIL
- HTTP：PASS（2026-12-20 21:45:41） PASS api code=200 t=0.004s
- 证书：FAIL（2026-12-20 21:45:40） FAIL localhost handshake-or-parse-failed
- 备份：FAIL（2026-12-20 21:45:40） FAIL db-dump gzip-integrity-failed age=0m file=db-20261220.sql.gz
- 对端：PASS（2026-12-20 21:45:41） PASS app-01.example.com code=200 t=0.004s
```

还有 Trivy 漏洞降噪告警与 Agent 巡检告警见下文；更多模板在 [`docs/alert-catalog.md`](docs/alert-catalog.md)。

---

## 🛡️ v0.3 新功能：WAF 攻击监测与分诊

安全告警最烦的不是“没有告警”，而是两种极端：WAF 原始日志一条条刷屏，或者为了安静把通知全关了。CronOwl 的 `checks/waf-attack.sh` 做的是 **SafeLine（雷池）攻击日志的“翻译 + 分诊”**：不直接转发原始日志，而是把一段时间窗口里的攻击压成一条人话，告诉你**有没有漏拦、要不要处理**。

```text
cron（每 5 分钟）
  └─ checks/waf-attack.sh（只读）
       ├─ docker exec safeline-pg psql → mgt_detect_log_basic
       ├─ 首次只记 max(id) 基线；之后只看 id > offset 的新攻击
       ├─ 30 分钟攒批（窗口内不推进 offset，不刷屏）
       ├─ 聚合：总数 / 拦截数 / Top 来源 IP+国家 / Top 攻击类型 / Top 路径
       └─ 三分支人话结论 → lib/alert.sh → 发送成功才推进 offset
```

- **只读，不动 WAF**：只执行 `SELECT`，不改规则、不自动封 IP、不开启 SafeLine webhook；WAF 管理口继续只监听回环，公网只暴露业务端口。
- **首次只建基线**：第一次运行只记录当前 `max(id)`，不会把历史攻击一次性补推。
- **30 分钟攒批，不刷屏**：`WAF_MIN_INTERVAL=1800` 内的新攻击只累计不发送；发送成功才推进位点，失败下一轮重试，攻击不丢。
- **三分支处置建议**：全拦 → 一般不用处理；部分漏拦 → 筛“已放行/仅记录”确认误报还是真攻击；全没拦 → 立刻看攻击日志并确认后端。
- **监控自身不静默**：读不到 WAF 日志时发送「WAF 攻击日志读取失败」，1 小时冷却，不让“库连不上”被当成“今天很安全”。
- **和 HTTP 探活配合**：对经过 WAF 的公网页面配 `HTTP_TARGETS`；WAF 误拦或弹挑战页返回 403/468 时，`http-probe.sh` 会因状态码不符直接告警，补齐“攻击日志 + 页面可用性”两条线。
- **可演练**：`DRY=1 WAF_FROM_ID=0 ...` 预览告警，不改状态、不发真实消息。

### 真实告警示例（全拦分支）

```text
【CronOwl 安全告警】网站被扫描攻击，WAF 已全部拦住
- 主机：edge-01.example.com（edge）
- 时间：12-20 21:10 ~ 12-20 21:40
- 新增攻击：18 次（已拦截 18 次，未拦截 0 次）
- 来源 Top3：203.0.113.10（美国，9 次）、198.51.100.7（德国，6 次）、192.0.2.25（新加坡，3 次）
- 类型 Top3：敏感路径/漏洞扫描 12 次、SQL 注入 4 次、跨站脚本(XSS) 2 次
- 目标路径 Top2：/wp-login.php（8 次）、/api/login（4 次）
- 影响：18 次全部被拦住，没有进到后端。这类扫描每天都有，多为自动化工具在探测，不用慌
- 处理：一般不用处理。想看详情登录 WAF 后台「攻击日志」，按来源 IP 或路径搜索即可；如果同一 IP 反复出现，考虑在 WAF 或防火墙临时封禁。
```

> 示例中的来源 IP 均为文档保留地址（`203.0.113.0/24`、`198.51.100.0/24`、`192.0.2.0/24`），非真实攻击来源。

### 三个分支，处理动作不一样

| 场景 | 告警首行 | 给值班人的动作 |
|---|---|---|
| 全部拦住（`unblocked=0`） | 网站被扫描攻击，WAF 已全部拦住 | 一般不用处理；同一 IP 反复出现再考虑临时封禁 |
| 部分没拦住 | 网站遭到攻击，WAF 有 N 次没拦住 | 登录后台筛“已放行/仅记录”逐条看：误报调规则，真攻击封 IP 并查后端日志 |
| 一次都没拦住 | 网站遭到攻击，WAF 一次都没拦住 | 立刻查攻击日志、确认后端有没有被打到，必要时先封来源 IP |

单批攻击达到 `WAF_VOLUME_REMIND`（默认 200）次时，还会追加一条“批量提醒”，提示可能是批量扫描。部分漏拦时的告警长这样：

```text
【CronOwl 安全告警】网站遭到攻击，WAF 有 4 次没拦住
- 主机：edge-01.example.com（edge）
- 时间：12-20 21:40
- 新增攻击：15 次（已拦截 11 次，未拦截 4 次）
- 来源 Top3：203.0.113.10（美国，8 次）、198.51.100.7（德国，5 次）、192.0.2.25（新加坡，2 次）
- 类型 Top3：SQL 注入 9 次、敏感路径/漏洞扫描 5 次、跨站脚本(XSS) 1 次
- 目标路径 Top2：/api/login（10 次）、/wp-login.php（5 次）
- 影响：其中 11 次已拦住，4 次没有拦截（放行或仅记录），需要确认是误报还是真被打进来了
- 处理：登录 WAF 后台 → 攻击日志，筛选「已放行/仅记录」逐条查看；确认是误报就调整规则，是真攻击就封禁来源 IP 并排查后端日志。
```

### 配置与启用

在 SafeLine 入口机的 `/etc/cronowl/cronowl.env` 中配置（大多数情况默认值即可）：

```bash
WAF_DOCKER="docker"
WAF_PG_CONTAINER="safeline-pg"
WAF_PG_USER="safeline-ce"
WAF_PG_DB="safeline-ce"
WAF_MIN_INTERVAL="1800"      # 攒批窗口：30 分钟最多一条
WAF_VOLUME_REMIND="200"      # 单批达到 200 次追加批量扫描提醒
WAF_FAIL_COOLDOWN="3600"     # WAF 日志读取失败告警的冷却时间
```

先演练，再入 cron：

```bash
# 首次基线演练（不写状态）
DRY=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh

# 预览从 id=0 开始的所有攻击（只读，不发真实告警、不改状态）
DRY=1 WAF_FROM_ID=0 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh
```

```cron
*/5 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh >/dev/null 2>&1
```

> 该模块依赖宿主机能执行 `docker exec safeline-pg psql ...`，只查询 SafeLine 的攻击日志表，不读取 WAF 管理账号，也不修改任何 WAF 配置。如果 SafeLine 升级后改了容器名或表结构，脚本会发「WAF 攻击日志读取失败」告警，改 `WAF_PG_*` 即可。详细排障见 [`docs/runbook.md`](docs/runbook.md)。

---

## 🤖 v0.2 新功能：Agent 后台定时巡检

v0.2 在原有 cron 检查之上增加了一个**可选的 Agent 后台定时巡检**：核心检查仍然是可读可改的 Shell 脚本，不需要常驻 Agent；只有配置了 `OWL_AGENT_CMD` 时，cron 才会按计划唤起外部 Agent CLI，对当前状态做一次“会诊”，并把结论压成一条“说人话”的告警。

```text
cron（每 30 分钟）
  └─ agent/patrol.sh
       ├─ 汇总 CronOwl 状态、Trivy 报告、磁盘/内存/负载、失败服务、异常容器、脱敏日志
       ├─ 把 agent/patrol-prompt.md + 巡检数据通过 stdin 交给外部 Agent CLI
       ├─ Agent 只回 SILENT，或一条【CronOwl Agent 巡检】结论
       └─ 同消息去重 + 冷却 → lib/alert.sh → 企微 / 飞书 / 钉钉 / Webhook
```

- **后台定时，不常驻**：由 cron 唤起，跑完即退出；不新增监听端口、不常驻守护进程。
- **只在有行动项时说话**：没有需要人处理的问题时，Agent 只输出 `SILENT`（或 `NO_ACTION`），CronOwl 不打扰群。
- **上下文有边界**：只发送有上限的状态摘要与主机信号，不把 `cronowl.env`、`site.conf` 或密钥发给 Agent；日志尾部会过滤 token/secret/webhook 等关键字。
- **失败也会告警**：Agent 超时、退出码非 0 或空输出时发送「Agent 后台巡检未完成」，避免静默失败被当成“一切正常”。
- **可演练、可回滚**：`DRY=1` 只运行并打印，不发送、不推进状态；状态写入 `/var/lib/cronowl/agent_patrol.json` 并进入每日汇总。

### 启用方式

在 `/etc/cronowl/cronowl.env` 中指定一个**从 stdin 读取提示词、向 stdout 输出答案**的 Agent 命令（留空即保持关闭）：

```bash
OWL_AGENT_CMD="claude -p"       # 示例：Claude Code；也可换成 codex exec - 或自定义脚本
OWL_AGENT_TIMEOUT="120"         # 单次巡检超时（秒）
OWL_AGENT_COOLDOWN="21600"      # 同一告警 6 小时内不重复提醒
OWL_AGENT_MAX_CONTEXT="12000"   # 发给 Agent 的巡检数据上限（字符）
```

先演练，再入 cron：

```bash
# 只运行、只打印，不发送、不改状态
DRY=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/agent/patrol.sh

# 验证告警通道（只打印，不推进真实状态）
ALERT_DRY_RUN=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/agent/patrol.sh
```

```cron
*/30 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/agent/patrol.sh >/dev/null 2>&1
```

> 提示词模板在 [`agent/patrol-prompt.md`](agent/patrol-prompt.md)，固定要求输出“哪里 / 什么时候 / 发现 / 影响 / 建议 / 依据”，并明确禁止自动修复和输出密钥。`OWL_AGENT_CMD` 由 root 配置并通过 `bash -c` 执行，只配置可信命令。

**Agent 巡检告警示例（输出结构）：**

```text
【CronOwl Agent 巡检】
- 哪里：app-01.example.com 根分区与备份任务
- 什么时候：2026-12-20 21:00:03
- 发现：根分区使用率 91%，同时 db-dump 备份任务连续 2 次失败
- 影响：继续写入可能触发磁盘写满，且当前没有新的可用数据库备份
- 建议：先清理日志与临时文件释放空间，再手动重跑 db-dump 并确认备份文件完整
- 依据：df、backup_freshness.json、run-and-alert 任务日志
```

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

如需启用 WAF 攻击监测（v0.3），入口机需要有运行中的 SafeLine（雷池）及其 `safeline-pg` 容器，宿主机能执行 `docker exec`；其他环境不需要安装 Docker。

> 脚本使用 GNU 工具链（`date -d`、`stat -c`、`gzip -t`、`flock` 等），推荐 Debian / Ubuntu 等 Linux 发行版。

### 2. 获取代码并安装

```bash
git clone https://github.com/wilhelmwang/cronowl.git cronowl
cd cronowl
chmod +x lib/*.sh checks/*.sh digest/*.sh agent/*.sh install.sh tests/*.sh

# 默认只打印安装计划，不改系统
./install.sh

# 确认后安装到 /opt/cronowl，并生成 /etc/cronowl 配置模板
sudo ./install.sh --apply
```

安装脚本**不会自动修改 crontab**，只会在最后打印建议的 cron 行，方便先审核。  
安装内容：复制 `lib/`、`checks/`、`digest/`、`agent/` 到 `/opt/cronowl`，创建 `/etc/cronowl` 与 `/var/lib/cronowl`，仅在配置文件不存在时复制模板并设置 `600` 权限。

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

# Agent 后台巡检演练（v0.2 可选，需先配置 OWL_AGENT_CMD）
DRY=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/agent/patrol.sh

# WAF 攻击监测演练（v0.3 可选，SafeLine 入口机）
DRY=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh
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

WAF 攻击监测示例（按需启用，仅 SafeLine 入口机）：

```cron
*/5 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh >/dev/null 2>&1
```

给已有备份 / 清理脚本套上失败告警：

```cron
5 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env \
  /opt/cronowl/lib/run-and-alert.sh db-dump /opt/backups/dump-db.sh >> /var/log/backup.log 2>&1
```

> `OWL_CONFIG` 默认为 `/etc/cronowl/cronowl.env`，如果使用默认路径可以省略；显式写出便于多实例或多环境部署。

### 6. 可选：启用 WAF 攻击监测（v0.3，SafeLine 入口机）

```bash
# 先确认本机能只读查询 SafeLine 攻击日志
docker exec safeline-pg psql -U safeline-ce -d safeline-ce -Atc \
  "SELECT COALESCE(max(id),0) FROM mgt_detect_log_basic;"

# 首次运行只建立基线；DRY=1 不写状态
DRY=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh

# 确认无误后加入 root crontab（每 5 分钟检查，30 分钟最多一条告警）
*/5 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh >/dev/null 2>&1
```

WAF 模块只读、不改规则、不自动封禁 IP；`WAF_*` 配置默认值适配标准 SafeLine 容器名，如果改过容器名/库名请同步修改 `/etc/cronowl/cronowl.env`。

### 7. 可选：启用 Agent 后台定时巡检（v0.2）

```bash
# 先确认 OWL_AGENT_CMD 能从 stdin 读提示词并向 stdout 输出结论
sudo vi /etc/cronowl/cronowl.env    # 填写 OWL_AGENT_CMD 等变量，留空表示关闭

# 确认有输出且不误发后，再加入 root crontab
*/30 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/agent/patrol.sh >/dev/null 2>&1
```

Agent 巡检不会常驻：每次由 cron 唤起，输出 `SILENT` 时保持安静，只有发现可行动问题才发一条“说人话”的巡检告警。详见上文「v0.2 新功能：Agent 后台定时巡检」与 [`docs/runbook.md`](docs/runbook.md)。

---

## 🤖 给 AI Agent 的提示词：让 Agent 自动配置监控

把下面这段提示词交给 Claude Code、Codex、Cursor、OpenCode 等能执行终端命令的 Agent，它会读取仓库、盘点主机、安装 CronOwl、生成配置、执行演练并按需写入 cron。

使用前只需做两件事：

- 把 `【任务输入】` 里的 `<...>` 替换成你的环境信息；不确定的项可以留空，让 Agent 先盘点再向你确认；
- **不要把真实 Secret、Webhook 或密码写进提示词**，让 Agent 从环境变量或本地临时文件读取，或在终端里交互输入。

````text
你是一名谨慎的 Linux SRE。请在当前主机（或我提供的 SSH 主机）上部署并配置 CronOwl，让监控通过 cron 自动运行。

如果当前目录不是 CronOwl 仓库，先执行：
git clone https://github.com/wilhelmwang/cronowl.git && cd cronowl

【任务输入】
- 目标主机：<本机 / SSH 别名；多台请列出>
- 主机名与角色：<例如 edge-01 / edge，或 app-01 / app，或 standalone>
- 必监控 URL：<name|url|expect_code|warn_seconds 列表；留空则由你发现候选后先向我确认>
- 证书域名：<domain|port|warn_days|fail_days；留空则从已确认 URL 和本机证书发现>
- 备份目标：<name|glob|warn_minutes|fail_minutes|check_gzip；留空则发现候选后确认>
- 对端互监：<peer name|url|expect_code；不启用写 none>
- 告警通道：<wecom-app | webhook | dry-run-only>；密钥从环境变量或临时文件读取，禁止回显和提交到 Git
- 是否启用 Trivy 周扫：<yes | no>
- 是否启用 WAF 攻击监测（v0.3，仅 SafeLine 入口机）：<yes | no | 先不启用>；如启用，先确认本机有 safeline-pg 且能只读查询，不要改 WAF 配置
- 是否启用 Agent 后台巡检（v0.2）：<yes | no | 先不启用>；如启用，OWL_AGENT_CMD 用我提供的命令，不要自行安装或登录 Agent CLI
- 是否允许直接写入配置和 root crontab：<yes | 先给计划等我确认>
- 额外约束：<维护窗口、禁止改动项、已有配置路径等；没有写无>

【执行要求】
1. 先阅读 README.md、install.sh、config/cronowl.env.example、config/site.example.conf 和 docs/runbook.md，确认当前仓库版本与脚本行为。不要提交、推送或改写 Git 历史。
2. 只读盘点：检查操作系统、root/sudo 权限、cron 服务，以及 bash、curl、jq、openssl、python3、gzip、flock 等依赖；检查现有 /etc/cronowl、/var/lib/cronowl、/opt/cronowl 和 crontab。任何写入前，先在 $HOME/cronowl-backup-<UTC时间戳>/ 备份已有配置、状态和 crontab，目录权限设为 700；已有配置只能合并，不能直接覆盖。
3. 发现监控目标：从 systemd、监听端口、nginx/caddy 配置、证书目录、常见备份目录（如 /var/backups、/backup、/opt）中找候选；HTTP 候选先用 curl 验证可达性和状态码，只监控本机或我确认过的目标，不做外部网段扫描。无法判断业务重要性或阈值时先问我，不要猜。
4. 执行安装：先运行 ./install.sh 查看计划；若依赖缺失，列出将安装的软件包后安装，不升级无关包。得到允许后执行 sudo ./install.sh --apply。若 sudo 需要密码但终端无法交互，停下来向我说明，不要绕过权限。
5. 生成配置：填写 /etc/cronowl/cronowl.env 与 /etc/cronowl/site.conf，保持属主 root、权限 600；使用 bash -n 校验两个配置文件。告警通道优先使用我提供的最小权限凭据；如果凭据缺失，写入 ALERT_DRY_RUN=1 并在报告中标记“真实告警待配置”，不要伪造或用明文密钥占位。Trivy 的 TRIVY_ACCEPTED_CVES 和 TRIVY_CLOSED_PATTERNS 只有在我明确给出时才填写。
6. 先本地验证，再碰生产：运行 bash tests/smoke.sh，必须看到 SMOKE_OK；然后对每个已启用检查设置 ALERT_DRY_RUN=1 手动运行一次（Trivy 额外设置 DRY=1），检查退出码、终端输出和 /var/lib/cronowl/ 下的 JSON 状态文件。Trivy 首次运行只建立基线，不要把存量漏洞当成新增告警。告警通道先用 ALERT_DRY_RUN=1 运行 lib/alert.sh --test；凭据齐全且允许真实发送时，只发送一条真实测试消息确认。
7. 配置 cron：备份 root crontab 后，用 `# >>> cronowl >>>` 和 `# <<< cronowl <<<` 标记块幂等写入，保留原有条目、不产生重复行；按 README 的示例频率配置 HTTP、证书、备份、对端互监、日报，以及启用后的 Trivy 周扫。确认 cron 服务处于运行状态，并用 crontab -l 核对结果。双机场景需要两端都配置对端互监并验证反向可达；如果只能登录一台，生成另一台的配置建议并在报告中说明未验证项。
8. 可选 WAF 攻击监测：只有我明确启用且本机运行 SafeLine（雷池）时才配置。先只读确认 `docker exec safeline-pg psql -U safeline-ce -d safeline-ce -Atc "SELECT COALESCE(max(id),0) FROM mgt_detect_log_basic;"` 可用（容器名/库名不同则向我确认后再填 `WAF_PG_*`，不要猜表结构）；运行 `bash tests/waf-attack-smoke.sh` 必须看到 `WAF_ATTACK_SMOKE_OK`；再用 `DRY=1 WAF_FROM_ID=0` 预览告警、用独立 `OWL_STATE_DIR` 验证首次基线，最后才写入每 5 分钟一次的 cron。不要修改 WAF 规则、不要封禁 IP、不要启用 SafeLine webhook。
9. 可选 Agent 巡检：只有我明确启用时才配置 `OWL_AGENT_CMD`；先运行 `bash tests/agent-patrol-smoke.sh` 并看到 `AGENT_PATROL_SMOKE_OK`，再用 `DRY=1` 验证真实 Agent 命令能读取 stdin 并输出 `SILENT` 或合规告警，最后才写入每 30 分钟一次的 cron。不要自行安装、登录或更换 Agent CLI。
10. 安全边界：CronOwl 的检查保持只读；不要修改 nginx/数据库/业务配置，不要改防火墙或 SSH，不要重启业务服务，不要删除现有状态或日志，不要修改 WAF 配置或自动封禁 IP，不要安装常驻守护进程或 Web 服务。所有命令输出、日志和最终报告中不得出现 Secret、Token、Webhook 完整值；不要开启 shell xtrace 调试含密钥的命令。
11. 如果任何步骤失败或出现歧义（例如端口冲突、配置已存在且无法合并、证书域名不匹配、告警通道不可达、WAF 数据库表不存在），停止破坏性操作并向我说明现状与可选方案，不要假装成功。
12. 最后用中文汇报：一张部署摘要表（主机/角色、安装路径、启用的检查与目标、cron 时间表、告警测试结果）；验证证据（SMOKE_OK、AGENT_PATROL_SMOKE_OK、WAF_ATTACK_SMOKE_OK、各检查退出码与状态文件）；备份目录和可直接执行的回滚命令（恢复配置与 crontab）；尚未完成或待我确认的事项；以及后续日常巡检入口。
````

> 提示词刻意保留了“先备份、先 dry-run、缺凭据先问”的约束。生产环境首次接入建议先把 `是否允许直接写入配置和 root crontab` 设为 `先给计划等我确认`，确认目标清单和告警通道后再让 Agent 落盘。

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
| `OWL_AGENT_CMD` | 可选：Agent 后台巡检命令，从 stdin 读提示词、向 stdout 输出结果；留空关闭 |
| `OWL_AGENT_TIMEOUT` | Agent 单次巡检超时秒数，默认 `120` |
| `OWL_AGENT_COOLDOWN` | Agent 相同告警抑制秒数，默认 `21600`（6 小时） |
| `OWL_AGENT_MAX_CONTEXT` | 发给 Agent 的巡检上下文最大字符数，默认 `12000` |
| `WAF_DOCKER` | 调用 SafeLine 容器的 Docker 命令，默认 `docker` |
| `WAF_PG_CONTAINER` | SafeLine PostgreSQL 容器名，默认 `safeline-pg` |
| `WAF_PG_USER` / `WAF_PG_DB` | SafeLine 数据库用户与库名，默认 `safeline-ce` |
| `WAF_MIN_INTERVAL` | WAF 新攻击攒批窗口（秒），默认 `1800`（30 分钟最多一条） |
| `WAF_VOLUME_REMIND` | 单批新增攻击达到该数量时追加“批量提醒”，默认 `200` |
| `WAF_FAIL_COOLDOWN` | WAF 攻击日志读取失败告警的冷却时间（秒），默认 `3600` |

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
| WAF 攻击监测（可选，SafeLine） | 首次只建基线；新攻击按 `WAF_MIN_INTERVAL` 攒批，三分支提示全拦/部分漏拦/全没拦；发送成功才推进位点，失败下轮重试；数据库读取失败单独告警（`WAF_FAIL_COOLDOWN` 冷却） |
| Agent 后台巡检（可选） | Agent 输出 `SILENT`/`NO_ACTION` 时不告警；有可行动结论时发送，并按消息哈希 + `OWL_AGENT_COOLDOWN` 去重；执行超时/失败/空输出单独告警 |
| 每日汇总 | 默认打印并追加历史日志；`--send` 推送日报，包含 WAF 攻击与 Agent 巡检状态（如已产生状态） |

> 真实告警长什么样、为什么这样写，见上文「讲人话的告警：真实输出示例」；更多模板见 [`docs/alert-catalog.md`](docs/alert-catalog.md)。

---

## 🔐 安全说明

- **不要把 `cronowl.env`、`site.conf`、状态文件、日志提交到 Git**；仓库的 `.gitignore` 已排除本地配置、密钥、日志与状态目录。
- 配置文件由 root 所有并设为 `600`；脚本不会把密钥写到命令行参数。
- 告警脚本会通过 `curl` 访问外部告警 API，请保护 Webhook 与企微 Secret；企微 token 缓存在状态目录中，权限为 `600`。
- 所有检查默认只读；安装脚本默认 dry-run；不自动修改 crontab；不自动重启业务。
- WAF 模块只对 SafeLine PostgreSQL 执行 `SELECT`；不修改 WAF 规则、不自动封 IP、不开启 SafeLine webhook、不读取 WAF 管理端口令；WAF 管理口应继续只监听回环，公网只暴露业务端口。
- `OWL_AGENT_CMD` 由 root 配置并通过 `bash -c` 执行，只配置可信命令；Agent 巡检只接收状态摘要与主机信号，不读取 `cronowl.env` / `site.conf` 中的密钥，提示词明确禁止自动修复。
- 不包含 Web 服务，也没有内置监听端口；Agent 巡检由 cron 唤起，跑完即退出，不常驻。
- 发现漏洞请按 [`SECURITY.md`](SECURITY.md) 私下报告，不要公开提 Issue 附带真实密钥或生产地址。

---

## 🎯 适用范围与限制

**适合：**

- 1–10 台 Linux 主机的小团队；
- 使用企业微信 / 飞书 / 钉钉接收告警；
- 希望“今天就能用起来”，能读懂和修改 Shell 脚本；
- 需要把备份、证书、对端存活、定时任务和镜像漏洞纳入监控，但不想维护重型平台；
- 使用 SafeLine（雷池）WAF，希望把攻击日志变成“要不要处理”的结论而不是刷屏；
- 可选：已经有可用的 Agent CLI（Claude Code、Codex 或自定义脚本），希望定时得到一份“说人话”的巡检结论。

**不适合：**

- 需要多租户、RBAC、复杂告警路由的大型组织；
- 需要长期指标存储、趋势分析、容量预测的场景（建议接 Prometheus + Grafana）；
- 期望自动修复、自动重启业务或 WAF 自动封禁/自动改规则的服务编排场景；
- 使用非 SafeLine WAF 且不愿自行适配查询脚本（当前 WAF 适配器面向 SafeLine / 雷池攻击日志表）；
- 不愿意提供外部 Agent CLI / 模型额度，却需要 Agent 巡检的场景（核心无 Agent 检查仍可独立使用）；
- 完全不想读脚本、只想点鼠标的产品化用户。

---

## 🗺️ Roadmap

- [x] v0.1：HTTP 探活、证书、备份、对端互监、任务包装、日报、Trivy 降噪、静态演示页
- [x] v0.2：可选 Agent 后台定时巡检（cron 唤起、说人话告警、同消息去重、失败告警、日报集成）
- [x] v0.3：SafeLine（雷池）WAF 攻击日志聚合与分诊（只读、首次基线、30 分钟攒批、三分支处置、读取失败告警）
- [ ] v0.4：SSH 爆破 / 新来源登录、AIDE 关键文件完整性、官方镜像 digest 变化巡检、云厂商告警回调转人话、静态状态页生成器
- [ ] v0.5：Prometheus 文本指标 / JSON 导出、更多通知渠道（Slack / Telegram / PagerDuty）、配置校验工具
- 详细的“不做什么”与版本边界见 [`docs/roadmap.md`](docs/roadmap.md)

---

## 🤝 参与贡献

见 [`CONTRIBUTING.md`](CONTRIBUTING.md)。欢迎提交新的检查插件、云厂商/IM 适配器和文档改进；提交前请先读 [`docs/open-source-release-checklist.md`](docs/open-source-release-checklist.md)，确保没有带入真实密钥、域名或主机信息。

## 📄 许可证

[Apache-2.0](LICENSE)。Copyright 2026 CronOwl Contributors.

> 项目最初来自一个真实双机生产环境的运维实践，感谢所有在生产环境里踩过的坑。
>
> 如果 CronOwl 帮你少看了几条无用告警，欢迎点个 **Star**，也欢迎把它带到你的小团队里。