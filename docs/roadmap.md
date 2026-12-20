# Roadmap

## v0.1 — 核心（已完成）

- HTTP 探活、证书、备份时效/完整性、对端互监
- 统一告警出口、cron 任务失败包装、日报
- Trivy 周检降噪
- 静态演示页

## v0.2 — 可选 Agent 后台巡检（已完成）

- `agent/patrol.sh`：cron 定时唤起外部 Agent CLI，汇总 CronOwl 状态与主机信号，生成“说人话”的巡检结论；
- `agent/patrol-prompt.md`：固定输出 `SILENT` 或一条可行动告警，避免刷屏；
- 去重、冷却、失败告警、`DRY=1` 演练、`agent_patrol.json` 状态与日报集成；
- 核心检查继续保持无 Agent、无守护进程；Agent 巡检默认关闭，按需启用。

## v0.3 — WAF 攻击监测（当前）

- `checks/waf-attack.sh`：只读聚合 SafeLine（雷池）WAF 攻击日志，首次建基线、30 分钟攒批、三分支人话处置建议、发送成功才推进位点、读取失败告警；
- `tests/waf-attack-smoke.sh`：离线冒烟测试，覆盖基线、攒批、全拦/部分漏拦/全没拦与数据库读取失败路径；
- README / 架构 / 告警目录 / Runbook 同步补充 WAF 亮点、真实样例与安全边界。

## v0.4 — 生产扩展插件

- `checks/ssh-watch.sh`：SSH 爆破与新来源登录；
- `checks/aide-check.sh`：关键文件完整性；
- `checks/image-digest.sh`：官方镜像 digest 变化告警；
- `checks/cloud-alarm.sh`：云厂商告警回调转人话；
- 可选静态状态页生成器（只生成 HTML，不引入常驻 Web 服务）。

## v0.5 — 生态与可视化

- Prometheus 文本指标 / JSON 导出（交给 Grafana 可视化，不自己造后台）；
- 更多通知渠道（Slack、Telegram、PagerDuty 等）；
- 一键迁移与配置校验工具。

## 非目标

- 多租户、RBAC、工单系统；
- 长期指标存储与时序数据库；
- 自动修复/自动重启业务服务、WAF 自动封禁或自动改规则；
- 让 Agent 巡检常驻或直接修改生产配置。