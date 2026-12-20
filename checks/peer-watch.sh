#!/usr/bin/env bash
# peer-watch.sh — reverse probe a peer host; alert after N consecutive failures.
# Config: PEER_NAME, PEER_URL, PEER_EXPECT_CODE, PEER_STREAK_N, PEER_RENOTIFY

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"
owl_load_site
owl_require_cmd curl jq || exit 2
owl_init_state_dir || exit 2

PEER_NAME="${PEER_NAME:-peer}"
PEER_URL="${PEER_URL:-}"
PEER_EXPECT_CODE="${PEER_EXPECT_CODE:-200}"
PEER_STREAK_N="${PEER_STREAK_N:-3}"
PEER_RENOTIFY="${PEER_RENOTIFY:-1800}"
[ -z "$PEER_URL" ] && { echo "PEER_URL is empty; configure $OWL_SITE_CONFIG" >&2; exit 2; }

count_file="$OWL_STATE_DIR/peer_fail_count"
alerted_file="$OWL_STATE_DIR/peer_alerted_at"
prev_count=$(cat "$count_file" 2>/dev/null || echo 0)
prev_status=$([ "$prev_count" -ge "$PEER_STREAK_N" ] && echo FAIL || echo OK)
now=$(date +%s)

out=$(curl -s -o /dev/null -m 8 -w '%{http_code} %{time_total}' "$PEER_URL" 2>/dev/null || true)
code="${out%% *}"; t="${out##* }"
if [ -n "$out" ] && [ "$code" = "$PEER_EXPECT_CODE" ]; then
  st=PASS; val="$PEER_NAME code=$code t=${t}s"
  echo 0 > "$count_file"; rm -f "$alerted_file"
else
  st=FAIL; val="$PEER_NAME code=${code:-timeout} expect=$PEER_EXPECT_CODE"
  echo $((prev_count + 1)) > "$count_file"
fi
checks=$(jq -n --arg id "$PEER_NAME" --arg st "$st" --arg val "$val" '[{id:$id,status:$st,value:$val}]')
owl_write_state peer_watch.json "$([ "$st" = PASS ] && echo PASS || echo FAIL)" "$checks" "$val"
owl_log "PEER_WATCH $st $val"
echo "PEER_WATCH status=$st value=$val"

if [ "$st" = "FAIL" ]; then
  count=$(cat "$count_file")
  if [ "$count" -ge "$PEER_STREAK_N" ]; then
    last=$(cat "$alerted_file" 2>/dev/null || echo 0)
    if [ $((now - last)) -ge "$PEER_RENOTIFY" ]; then
      msg="【CronOwl 告警】对端主机探活失败
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 对端：${PEER_NAME} ${PEER_URL}
- 时间：$(owl_ts)
- 已连续失败：${count} 次（阈值 ${PEER_STREAK_N}）
- 最近结果：${val}
- 处理：先确认对端主机/网络是否整体不可达，再检查入口层和服务进程。"
      owl_send_alert "$msg" && date +%s > "$alerted_file"
    fi
  fi
  exit 1
fi

if [ "$prev_status" = "FAIL" ]; then
  owl_send_alert "【CronOwl 恢复】对端主机已恢复
- 主机：${OWL_HOST_NAME}
- 对端：${PEER_NAME} ${PEER_URL}
- 时间：$(owl_ts)
- 结果：${val}"
fi
exit 0