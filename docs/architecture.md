# 架构说明

## 1. 设计目标

CronOwl 的目标不是替代 Prometheus、Zabbix 或云监控，而是补齐小团队最容易缺失的一层：

- **外部视角探活**：从一台机器看另一台机器和公网服务是否正常；
- **备份/证书这类“低频但致命”的检查**；
- **只推可行动告警**，并且用尽量少的基础设施运行。

核心约束：

1. 无常驻进程：全部由 cron 触发（可选 Agent 巡检同样按 cron 唤起，跑完即退出）；
2. 无数据库：状态是 JSON / 纯文本；
3. 无自动修复：脚本只读、只告警；
4. 配置和代码分离；
5. 任何告警都能被人直接读懂并采取行动。

## 2. 组件

```mermaid
flowchart TB
    subgraph HostA[Host A / edge]
      cronA[cron] --> httpA[http-probe]
      cronA --> certA[cert-check]
      cronA --> backupA[backup-freshness]
      cronA --> peerA[peer-watch]
      cronA --> trivyA[trivy-scan]
      httpA --> commonA[lib/common.sh]
      certA --> commonA
      backupA --> commonA
      peerA --> commonA
      trivyA --> commonA
      commonA --> alertA[lib/alert.sh]
      httpA --> stateA[(/var/lib/cronowl)]
      certA --> stateA
      backupA --> stateA
      peerA --> stateA
      trivyA --> stateA
      digestA[digest/daily.sh] --> stateA
      digestA --> alertA
      cronA -.->|可选 v0.2| patrolA[agent/patrol.sh]
      stateA -.->|snapshot| patrolA
      patrolA --> agentCLI[Agent CLI / LLM]
      patrolA --> alertA
      patrolA --> stateA
    end
    alertA --> chat[WeCom / Feishu / DingTalk / Webhook]
    peerA -.HTTP probe.-> HostB[Host B / app]
    HostB -.reverse probe.-> HostA
```

| 文件 | 职责 |
|---|---|
| `lib/common.sh` | 加载配置、日志、冷却状态、状态 JSON 写入 |
| `lib/alert.sh` | 统一告警出口，支持企微应用和多种群机器人 Webhook |
| `lib/run-and-alert.sh` | 为已有 cron 任务套失败告警和 30 分钟去重 |
| `checks/http-probe.sh` | 公网 / 内网 HTTP 探活 |
| `checks/cert-check.sh` | TLS 证书握手与有效期 |
| `checks/backup-freshness.sh` | 最新备份时间与 gzip 完整性 |
| `checks/peer-watch.sh` | 对端主机反向探测与连续失败阈值 |
| `checks/trivy-scan.sh` | 容器镜像漏洞周检与降噪 |
| `digest/daily.sh` | 汇总本机状态为日报 |
| `agent/patrol.sh` | 可选：cron 唤起外部 Agent，汇总状态与主机信号后只推送可行动结论 |
| `agent/patrol-prompt.md` | Agent 巡检提示词：约束输出 `SILENT` 或一条“说人话”告警 |

## 3. 状态模型

每个检查写一份独立 JSON，例如 `http_probe.json`：

```json
{
  "ts": "2026-12-20 14:39:01",
  "host": "edge-01.example.com",
  "role": "edge",
  "status": "PASS",
  "summary": "fail=0 warn=0",
  "checks": [
    {"id": "api", "status": "PASS", "value": "api code=200 t=0.12s"}
  ]
}
```

状态目录默认 `/var/lib/cronowl`，权限应由 root 管理。备份状态文件没有价值时可以删除，下一次检查会自动重建；删除后首次运行会按“首次基线”处理，不会把历史当新告警。

## 4. 告警路径

1. 检查脚本发现异常；
2. 通过 `cooldown` 文件判断是否在冷却期内；
3. 调用 `lib/alert.sh:send_alert`；
4. 根据配置选择：
   - 企微自建应用（带 token 缓存与失效重试）；
   - 群机器人 / 飞书 / 钉钉 / 通用 Webhook；
   - 无配置或 `ALERT_DRY_RUN=1` 时只打印；
5. 发送成功后标记冷却，发送失败记录日志并返回非零，让外层任务可以继续被监控。

## 5. 双机互监

两台主机各自运行 `peer-watch.sh`，互相探测对方的一个稳定 HTTP 端点：

- 每 2 分钟探测一次；
- 连续 3 次失败才告警（避免瞬时抖动）；
- 持续失败每 30 分钟重提醒一次；
- 恢复后发一条恢复通知。

这样即使入口机整体宕机，业务机仍能反向发现并尝试告警（前提是业务机自身可用且告警出口可达）。

## 6. Trivy 周检降噪模型

`checks/trivy-scan.sh` 把每个镜像的漏洞拆成四类：

1. **可修复**：Trivy 给出了 `FixedVersion`，且不属于闭源/已接受项；
2. **暂无补丁**：没有 `FixedVersion`，只观察；
3. **闭源镜像**：通过 `TRIVY_CLOSED_PATTERNS` 匹配，不逐条催办，随官方镜像更新；
4. **已接受观察**：通过 `TRIVY_ACCEPTED_CVES` 显式接受的风险。

只在以下情况告警：新增可修复漏洞、扫描失败、首次建立基线、超过 28 天的待办提醒。状态按 `仓库|CVE|包` 比对，镜像版本升级不会把旧漏洞重复当成新增。

## 7. 可选 Agent 后台巡检（v0.2）

`agent/patrol.sh` 是可选模块，不配置 `OWL_AGENT_CMD` 时直接退出，不影响 v0.1 的无 Agent 核心检查。

1. cron 按计划（如每 30 分钟）唤起 `agent/patrol.sh`；
2. 脚本收集有界上下文：CronOwl 状态摘要、Trivy 报告头部、磁盘/内存/负载、失败的 systemd 单元、异常容器、脱敏日志尾部；
3. 把 `agent/patrol-prompt.md` 与上下文通过 stdin 交给外部 Agent 命令（任意“读 stdin、写 stdout”的 CLI）；
4. Agent 只输出 `SILENT` 或一条 `【CronOwl Agent 巡检】` 消息；
5. 脚本做消息哈希 + 冷却去重，通过 `lib/alert.sh` 发送，并写入 `agent_patrol.json`；
6. Agent 超时、非零退出或空输出都会单独告警，避免“巡检静默失败”。

## 8. 安全边界

- 检查脚本只读系统状态和网络，不写业务配置；
- 安装脚本默认 dry-run，不自动改 crontab；
- 凭据只存在 root 600 的 `cronowl.env`；
- 不提供 Web 服务，默认不新增监听端口；
- Agent 巡检默认关闭，命令由 root 配置决定；提示词明确禁止自动修复，脚本不会把配置或密钥文件发给 Agent；
- 如果后续增加静态状态页，应由现有反向代理提供，并限制为内网或加认证。