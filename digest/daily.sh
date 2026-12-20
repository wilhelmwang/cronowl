#!/usr/bin/env bash
# daily.sh — build a compact daily digest from local state files.
# Usage: digest/daily.sh [--send]
# Without --send, prints to stdout and appends to $OWL_STATE_DIR/digest_history.log.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"
owl_require_cmd jq || exit 2
owl_init_state_dir || exit 2

send=0
[ "${1:-}" = "--send" ] && send=1

overall=PASS
lines=()
append_state() {
  local label="$1" file="$2"
  if [ -f "$OWL_STATE_DIR/$file" ]; then
    local st ts detail
    st=$(jq -r '.status // "UNKNOWN"' "$OWL_STATE_DIR/$file" 2>/dev/null || echo UNKNOWN)
    ts=$(jq -r '.ts // "-"' "$OWL_STATE_DIR/$file" 2>/dev/null || echo -)
    detail=$(jq -r '[.checks[]? | "\(.status) \(.value)"] | join("；")' "$OWL_STATE_DIR/$file" 2>/dev/null | head -c 600)
    [ "$st" = "FAIL" ] && overall=FAIL
    [ "$st" = "WARN" ] && [ "$overall" = "PASS" ] && overall=WARN
    lines+=("- ${label}：${st}（${ts}）${detail:+ ${detail}}")
  else
    lines+=("- ${label}：未运行")
  fi
}

append_state "HTTP" http_probe.json
append_state "证书" cert_check.json
append_state "备份" backup_freshness.json
append_state "对端" peer_watch.json
if [ -n "${OWL_AGENT_CMD:-}" ] || [ -f "$OWL_STATE_DIR/agent_patrol.json" ]; then
  append_state "Agent 巡检" agent_patrol.json
fi
if [ -f "$OWL_STATE_DIR/waf_attack.json" ]; then
  append_state "WAF 攻击" waf_attack.json
fi

msg="【CronOwl 日报】$(date '+%F')
主机：${OWL_HOST_NAME}（${OWL_ROLE}）
整体：${overall}
$(printf '%s\n' "${lines[@]}")"

printf '%s\n' "$msg"
printf '[%s] overall=%s\n' "$(owl_ts)" "$overall" >> "$OWL_STATE_DIR/digest_history.log"
if [ "$send" = "1" ]; then
  owl_send_alert "$msg"
fi