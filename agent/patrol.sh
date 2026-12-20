#!/usr/bin/env bash
# patrol.sh — optional Agent background patrol (v0.2).
# Feeds a bounded monitoring/system snapshot to an external agent command over stdin,
# then sends only actionable plain-language output through the unified alert egress.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"
owl_require_cmd jq sha256sum timeout || exit 2
owl_init_state_dir || exit 2

if [ -z "${OWL_AGENT_CMD:-}" ]; then
  echo "AGENT_PATROL disabled: OWL_AGENT_CMD is empty"
  exit 0
fi

PROMPT_TEMPLATE="${OWL_AGENT_PROMPT:-$ROOT/agent/patrol-prompt.md}"
if [ ! -f "$PROMPT_TEMPLATE" ]; then
  echo "agent prompt template not found: $PROMPT_TEMPLATE" >&2
  exit 2
fi
AGENT_TIMEOUT="${OWL_AGENT_TIMEOUT:-120}"
AGENT_COOLDOWN="${OWL_AGENT_COOLDOWN:-21600}"
MAX_CONTEXT="${OWL_AGENT_MAX_CONTEXT:-12000}"
case "$AGENT_TIMEOUT" in ''|*[!0-9]*) AGENT_TIMEOUT=120 ;; esac
case "$AGENT_COOLDOWN" in ''|*[!0-9]*) AGENT_COOLDOWN=21600 ;; esac
case "$MAX_CONTEXT" in ''|*[!0-9]*) MAX_CONTEXT=12000 ;; esac

tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/cronowl-agent.XXXXXX") || exit 2
trap 'rm -rf "$tmp_dir"' EXIT
prompt_file="$tmp_dir/prompt.txt"
resp_file="$tmp_dir/resp.txt"
err_file="$tmp_dir/err.txt"

collect_context() {
  local failed_units bad_containers f state_file
  echo "时间：$(owl_ts)"
  echo "主机名：$OWL_HOST_NAME（$OWL_ROLE）"
  echo "系统：$(uname -srm 2>/dev/null || echo unknown)"
  echo "运行时长：$(cut -d. -f1 /proc/uptime 2>/dev/null || echo unknown) 秒"
  echo "负载：$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo unknown)"
  if command -v free >/dev/null 2>&1; then
    echo "内存（MB）："
    free -m 2>/dev/null | head -n 2 || true
  fi
  echo "磁盘使用率达到 80% 的分区："
  df -P 2>/dev/null | awk 'NR==1 || ($5+0)>=80' | head -n 20 || true
  if command -v systemctl >/dev/null 2>&1; then
    failed_units=$(systemctl --failed --no-legend --no-pager 2>/dev/null | head -n 20 || true)
    if [ -n "$failed_units" ]; then
      echo "失败的 systemd 单元："
      printf '%s\n' "$failed_units"
    fi
  fi
  if command -v docker >/dev/null 2>&1; then
    bad_containers=$(
      {
        timeout 5 docker ps --filter status=restarting --format '{{.Names}} {{.Status}}' 2>/dev/null || true
        timeout 5 docker ps --filter health=unhealthy --format '{{.Names}} {{.Status}}' 2>/dev/null || true
      } | sort -u | head -n 20
    )
    if [ -n "$bad_containers" ]; then
      echo "异常容器："
      printf '%s\n' "$bad_containers"
    fi
  fi
  echo "CronOwl 状态摘要："
  for f in http_probe.json cert_check.json backup_freshness.json peer_watch.json trivy-report-latest.txt; do
    state_file="$OWL_STATE_DIR/$f"
    [ -f "$state_file" ] || continue
    case "$f" in
      *.json)
        jq -c '{ts:.ts,status:.status,summary:.summary,checks:[.checks[]?|{id,status,value}]}' "$state_file" 2>/dev/null | head -c 3000 || true
        echo
        ;;
      *)
        echo "--- $f (head) ---"
        head -n 60 "$state_file" 2>/dev/null || true
        ;;
    esac
  done
  if [ -f "$OWL_LOG" ]; then
    echo "最近 CronOwl 日志（脱敏后尾部）："
    tail -n 25 "$OWL_LOG" 2>/dev/null | grep -viE 'token|secret|webhook|authorization|api[_-]?key' | cut -c1-300 || true
  fi
}

{
  cat "$PROMPT_TEMPLATE"
  echo
  echo "===== 巡检数据开始 ====="
  collect_context
  echo "===== 巡检数据结束 ====="
} | head -c "$MAX_CONTEXT" > "$prompt_file"

echo "AGENT_PATROL starting host=$OWL_HOST_NAME role=$OWL_ROLE"
if timeout "${AGENT_TIMEOUT}s" bash -c "$OWL_AGENT_CMD" < "$prompt_file" > "$resp_file" 2> "$err_file"; then
  rc=0
else
  rc=$?
fi

if [ "$rc" -ne 0 ]; then
  reason="agent command exited rc=$rc"
  [ "$rc" -eq 124 ] && reason="agent command timed out after ${AGENT_TIMEOUT}s"
  err_tail=$(grep -viE 'token|secret|api[_-]?key|authorization|password' "$err_file" 2>/dev/null | tail -n 5 | head -c 500 || true)
  [ -n "$err_tail" ] || err_tail="（错误输出已省略）"
  msg="【CronOwl 告警】Agent 后台巡检未完成
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 时间：$(owl_ts)
- 原因：${reason}
- 错误尾部：
${err_tail}
- 处理：检查 OWL_AGENT_CMD、Agent CLI 登录状态和网络；这轮巡检没有产生结论，不要当作巡检通过。"
  owl_log "AGENT_PATROL FAIL ${reason}"
  echo "AGENT_PATROL status=FAIL reason=${reason}"
  if [ "${DRY:-0}" = "1" ]; then
    printf '%s\n' "$msg"
  else
    owl_write_state agent_patrol.json FAIL "$(jq -n --arg st FAIL --arg v "$reason" '[{id:"agent-patrol",status:$st,value:$v}]')" "exec_failed"
    if owl_cooldown_ok agent_patrol_fail 3600; then
      owl_send_alert "$msg" && owl_cooldown_mark agent_patrol_fail
    fi
  fi
  exit 1
fi

resp=$(cat "$resp_file" 2>/dev/null || true)
compact=$(printf '%s' "$resp" | tr -d '[:space:]')
if [ -z "$compact" ]; then
  msg="【CronOwl 告警】Agent 后台巡检未完成
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 时间：$(owl_ts)
- 原因：agent command returned empty output
- 处理：检查 OWL_AGENT_CMD 是否从 stdin 读取提示词并向 stdout 输出结论。"
  owl_log "AGENT_PATROL FAIL empty_output rc=$rc"
  echo "AGENT_PATROL status=FAIL reason=empty_output"
  if [ "${DRY:-0}" = "1" ]; then
    printf '%s\n' "$msg"
  else
    owl_write_state agent_patrol.json FAIL "$(jq -n --arg st FAIL --arg v "empty_output" '[{id:"agent-patrol",status:$st,value:$v}]')" "exec_failed"
    if owl_cooldown_ok agent_patrol_fail 3600; then
      owl_send_alert "$msg" && owl_cooldown_mark agent_patrol_fail
    fi
  fi
  exit 1
fi

if [ "${compact^^}" = "SILENT" ] || [ "${compact^^}" = "NO_ACTION" ]; then
  owl_log "AGENT_PATROL PASS silent"
  echo "AGENT_PATROL status=PASS result=silent"
  if [ "${DRY:-0}" = "1" ]; then
    exit 0
  fi
  owl_write_state agent_patrol.json PASS "$(jq -n --arg st PASS --arg v silent '[{id:"agent-patrol",status:$st,value:$v}]')" "silent"
  exit 0
fi

if [[ "$resp" == *"【CronOwl Agent 巡检】"* ]]; then
  msg="$resp"
else
  msg="【CronOwl Agent 巡检】
${resp}"
fi
msg=$(printf '%s' "$msg" | head -c 1800)
hash=$(printf '%s' "$msg" | sha256sum | awk '{print $1}')
last_hash=$(cat "$OWL_STATE_DIR/agent_patrol_hash" 2>/dev/null || true)
echo "AGENT_PATROL status=WARN hash=${hash:0:12}"
owl_log "AGENT_PATROL WARN hash=${hash:0:12}"

if [ "${DRY:-0}" = "1" ]; then
  printf '%s\n' "$msg"
  exit 0
fi

owl_write_state agent_patrol.json WARN "$(jq -n --arg st WARN --arg v "actionable hash=${hash:0:12}" '[{id:"agent-patrol",status:$st,value:$v}]')" "actionable"
if [ "$hash" = "$last_hash" ] && ! owl_cooldown_ok agent_patrol "$AGENT_COOLDOWN"; then
  owl_log "AGENT_PATROL SUPPRESSED duplicate hash=${hash:0:12}"
  echo "AGENT_PATROL action=suppressed reason=duplicate"
  exit 0
fi
if owl_send_alert "$msg"; then
  owl_cooldown_mark agent_patrol
  printf '%s\n' "$hash" > "$OWL_STATE_DIR/agent_patrol_hash"
  echo "AGENT_PATROL action=sent"
  exit 0
fi
owl_log "AGENT_PATROL ALERT_FAIL hash=${hash:0:12}"
echo "AGENT_PATROL action=alert_failed" >&2
exit 1