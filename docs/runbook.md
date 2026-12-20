# Runbook

## 1. 新增一个 HTTP 监控目标

编辑 `/etc/cronowl/site.conf` 的 `HTTP_TARGETS`，追加一行：

```text
pay|https://pay.example.com/health|200|1.5
```

然后手动跑一次：

```bash
sudo OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/http-probe.sh
```

确认状态文件：

```bash
jq . /var/lib/cronowl/http_probe.json
```

## 2. 测试告警通道

```bash
# 只打印，不发送
ALERT_DRY_RUN=1 /opt/cronowl/lib/alert.sh --test "hello"

# 真发一条（确认通道配置正确后）
/opt/cronowl/lib/alert.sh --test "CronOwl 通道测试"
```

失败时查看：

```bash
tail -n 30 /var/log/cronowl.log
```

常见原因：

- 企微应用：`60020` 表示服务器出口 IP 不在应用可信 IP 列表；
- Webhook：域名未匹配到已知平台时按通用 JSON 发送，需要目标端接受 `{"msgtype":"text","text":{"content":"..."}}`；
- `curl` 超时：服务器无法访问外网或 DNS 异常。

## 3. 轮换密钥

1. 在告警平台重新生成 secret / webhook；
2. 编辑 `/etc/cronowl/cronowl.env`；
3. 如果使用企微自建应用，删除 `/var/lib/cronowl/wecom_token.json`；
4. 运行 `alert.sh --test` 验证；
5. 确认旧密钥已失效。

## 4. 调整阈值

所有阈值都在 `/etc/cronowl/site.conf` 或检查脚本环境变量里，改完手动跑一次检查并看 JSON 状态即可，不需要重启任何服务。

## 5. 某天开始收不到告警

按顺序检查：

```bash
# 1) cron 是否还在
crontab -l | grep cronowl

# 2) 手动执行是否有输出
OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/http-probe.sh; echo rc=$?

# 3) 是否处于冷却期
ls -l /var/lib/cronowl/cooldown_*

# 4) 告警日志
tail -n 50 /var/log/cronowl.log
```

排查期间不要直接删除状态目录；先确认不是脚本报错或依赖缺失。

## 6. 回滚

- 脚本文件：从上一版 release 覆盖 `/opt/cronowl` 即可；
- 配置：恢复 `/etc/cronowl/*.conf` 备份；
- cron：恢复你的 crontab 备份；
- 状态：删除 `/var/lib/cronowl/*.json` 会让下次运行重新建立基线，不会误报历史问题。

## 7. Agent 后台巡检（v0.2 可选）

启用前确认已安装并登录可用的 Agent CLI（或自定义脚本），并能从 stdin 读取提示词、向 stdout 输出结果。

```bash
# /etc/cronowl/cronowl.env
OWL_AGENT_CMD="claude -p"        # 或 codex exec --skip-git-repo-check -，或自定义脚本
OWL_AGENT_TIMEOUT="120"
OWL_AGENT_COOLDOWN="21600"
OWL_AGENT_MAX_CONTEXT="12000"
```

先演练，再入 cron：

```bash
# 只跑并打印，不发送、不更新状态/冷却
DRY=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/agent/patrol.sh

# 验证告警通道（不更新真实状态；ALERT_DRY_RUN 下只打印）
ALERT_DRY_RUN=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/agent/patrol.sh

# 每 30 分钟后台定时巡检
*/30 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/agent/patrol.sh >/dev/null 2>&1
```

排障：

```bash
jq . /var/lib/cronowl/agent_patrol.json
tail -n 30 /var/log/cronowl.log
# 如果模型一直输出相同告警，冷却期内会去重；需要重新提醒可删除：
rm -f /var/lib/cronowl/agent_patrol_hash /var/lib/cronowl/cooldown_agent_patrol
```

安全说明：`OWL_AGENT_CMD` 由 root 所有的 `cronowl.env` 决定，不要配置不可信的脚本；Agent 只收到状态摘要和主机信号，不会收到配置中的密钥。暂时关闭 Agent 巡检时把 `OWL_AGENT_CMD=""` 并删除对应 cron 行即可。

## 8. WAF 攻击监测（v0.3 可选，需 SafeLine / 雷池）

该模块默认只读调用本机 SafeLine 的 PostgreSQL 容器，适用于入口机。先确认容器名、数据库名与表结构未改：

```bash
docker exec safeline-pg psql -U safeline-ce -d safeline-ce -Atc \
  "SELECT COALESCE(max(id),0) FROM mgt_detect_log_basic;"
```

配置见 `/etc/cronowl/cronowl.env` 的 `WAF_*` 变量（模板已给出默认值）。先演练，再入 cron：

```bash
# 首次基线（不写状态）
DRY=1 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh

# 预览从 id=0 开始的所有攻击（只读，不改状态、不发真实告警）
DRY=1 WAF_FROM_ID=0 OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh

# 用独立状态目录跑一遍首次基线
OWL_STATE_DIR=/tmp/cronowl-waf-drill OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh
```

```cron
*/5 * * * * OWL_CONFIG=/etc/cronowl/cronowl.env /opt/cronowl/checks/waf-attack.sh >/dev/null 2>&1
```

排障：

```bash
jq . /var/lib/cronowl/waf_attack.json
cat /var/lib/cronowl/waf_attack.offset /var/lib/cronowl/waf_attack.last
tail -n 30 /var/log/cronowl.log | grep WAF_ATTACK
```

- 状态为 `FAIL` 且日志有 `WAF_ATTACK_FAIL`：检查 `safeline-pg` 是否在运行、`WAF_PG_DB` 与 `mgt_detect_log_basic` 是否仍存在；读取失败不会推进 offset，修复后自动重试。
- 新攻击在 `WAF_MIN_INTERVAL` 静默窗口内只累积不发送，状态为 `BUFFERED`，offset 不推进；下一窗口一起发出。
- 发送失败时 offset 不推进，下一轮重试；不要手工改 offset，除非确认要跳过/重放攻击记录（`WAF_FROM_ID` 可用于临时演练）。
- 本模块不修改 SafeLine 规则、不自动封禁 IP、不启用 SafeLine webhook；管理口只应监听回环，公网只暴露业务端口。

## 9. 备份与安全

- `cronowl.env` 与 `site.conf` 必须 `chmod 600`，属主 root；
- 不要把状态目录、日志、配置文件纳入公开仓库；
- 本项目的检查不应以非 root 用户运行时暴露凭据；如需降权，请只为状态目录和日志目录授予最小权限。