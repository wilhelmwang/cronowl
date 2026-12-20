#!/usr/bin/env bash
# run-and-alert.sh — wrap a cron task that only writes logs.
#
# Usage: run-and-alert.sh <task-name> <command> [args...]
# Behavior:
#   - task exits 0: pass output through, no alert
#   - task exits non-zero: alert with task name, exit code and output tail
#   - same task is suppressed for OWL_TASK_COOLDOWN seconds (default 1800)

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=common.sh
. "$ROOT/lib/common.sh"

name="${1:-}"
if [ -z "$name" ]; then
  echo "usage: $0 <task-name> <command> [args...]" >&2
  exit 2
fi
shift
if [ "$#" -eq 0 ]; then
  echo "usage: $0 <task-name> <command> [args...]" >&2
  exit 2
fi

owl_init_state_dir || exit 2
OUT=$(mktemp "${TMPDIR:-/tmp}/cronowl-run.XXXXXX")
trap 'rm -f "$OUT"' EXIT

"$@" > "$OUT" 2>&1
rc=$?
cat "$OUT"
if [ "$rc" -eq 0 ]; then
  exit 0
fi

tail_txt=$(tail -n 12 "$OUT" | head -c 800)
owl_log "TASK_FAIL name=$name rc=$rc"
if owl_cooldown_ok "task_$name" "${OWL_TASK_COOLDOWN:-1800}"; then
  msg="【CronOwl 告警】定时任务失败
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 任务：${name}
- 退出码：${rc}
- 时间：$(owl_ts)
- 输出尾部：
${tail_txt}
- 处理：登录主机查看任务日志后重跑；同名任务 ${OWL_TASK_COOLDOWN:-1800} 秒内不重复提醒。"
  owl_send_alert "$msg" && owl_cooldown_mark "task_$name"
else
  owl_log "TASK_ALERT_SUPPRESSED name=$name"
fi
exit "$rc"