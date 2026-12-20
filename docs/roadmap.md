# Roadmap

## v0.1 — 核心（当前）

- HTTP 探活、证书、备份时效/完整性、对端互监
- 统一告警出口、cron 任务失败包装、日报
- Trivy 周检降噪
- 静态演示页

## v0.2 — 生产扩展插件

- `checks/ssh-watch.sh`：SSH 爆破与新来源登录；
- `checks/aide-check.sh`：关键文件完整性；
- `checks/waf-attack.sh`：WAF 攻击日志聚合；
- `checks/image-digest.sh`：官方镜像 digest 变化告警；
- `checks/cloud-alarm.sh`：云厂商告警回调转人话；
- 可选静态状态页生成器（只生成 HTML，不引入常驻 Web 服务）。

## v0.3 — 生态与可视化

- Prometheus 文本指标 / JSON 导出（交给 Grafana 可视化，不自己造后台）；
- 更多通知渠道（Slack、Telegram、PagerDuty 等）；
- 一键迁移与配置校验工具。

## 非目标

- 多租户、RBAC、工单系统；
- 长期指标存储与时序数据库；
- 自动修复/自动重启业务服务。