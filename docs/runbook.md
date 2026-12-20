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

## 7. 备份与安全

- `cronowl.env` 与 `site.conf` 必须 `chmod 600`，属主 root；
- 不要把状态目录、日志、配置文件纳入公开仓库；
- 本项目的检查不应以非 root 用户运行时暴露凭据；如需降权，请只为状态目录和日志目录授予最小权限。