#!/usr/bin/env bash
# http-probe.sh — probe HTTP endpoints and alert on status / latency thresholds.
# Config: HTTP_TARGETS lines: name|url|expect_code|warn_seconds

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"
owl_load_site
owl_require_cmd curl jq || exit 2
owl_init_state_dir || exit 2

if [ -z "${HTTP_TARGETS:-}" ]; then
  echo "HTTP_TARGETS is empty; configure $OWL_SITE_CONFIG" >&2
  exit 2
fi

checks='[]'
nf=0; nw=0
failed_names=""
while IFS='|' read -r name url expect slow; do
  name="${name#"${name%%[![:space:]]*}"}"; name="${name%"${name##*[![:space:]]}"}"
  [ -z "$name" ] && continue
  case "$name" in \#*) continue ;; esac
  expect="${expect:-200}"
  slow="${slow:-1.5}"
  out=$(curl -s -o /dev/null -m 8 -w '%{http_code} %{time_total}' "$url" 2>/dev/null || true)
  code="${out%% *}"; t="${out##* }"
  if [ -z "$out" ] || [ "$code" = "000" ]; then
    st=FAIL; val="$name code=timeout"
  elif [ "$code" != "$expect" ]; then
    st=FAIL; val="$name code=$code expect=$expect"
  elif awk -v x="${t:-0}" -v lim="$slow" 'BEGIN{exit !(x>lim)}'; then
    st=WARN; val="$name code=$code t=${t}s slow>${slow}s"
  else
    st=PASS; val="$name code=$code t=${t}s"
  fi
  case "$st" in FAIL) nf=$((nf+1)); failed_names="$failed_names $name" ;; WARN) nw=$((nw+1)) ;; esac
  checks=$(jq --arg id "$name" --arg st "$st" --arg val "$val" \
    '. + [{id:$id,status:$st,value:$val}]' <<<"$checks")
  owl_log "HTTP_PROBE $st $val"
done <<< "$HTTP_TARGETS"

if [ "$nf" -gt 0 ]; then overall=FAIL; elif [ "$nw" -gt 0 ]; then overall=WARN; else overall=PASS; fi
owl_write_state http_probe.json "$overall" "$checks" "fail=$nf warn=$nw"
prev=$(cat "$OWL_STATE_DIR/http_probe.last" 2>/dev/null || echo PASS)
echo "$overall" > "$OWL_STATE_DIR/http_probe.last"
echo "HTTP_PROBE status=$overall fail=$nf warn=$nw"

if [ "$overall" = "FAIL" ]; then
  if owl_cooldown_ok http_probe 900; then
    msg="【CronOwl 告警】HTTP 探活失败
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 时间：$(owl_ts)
- 失败项：${failed_names# }
- 详情：$(jq -r '.checks[] | select(.status=="FAIL") | .value' "$OWL_STATE_DIR/http_probe.json" | head -n 8)
- 处理：检查服务进程、反向代理和上游健康；恢复后会自动记录恢复。"
    owl_send_alert "$msg" && owl_cooldown_mark http_probe
  fi
  exit 1
elif [ "$prev" = "FAIL" ] && [ "$overall" = "PASS" ]; then
  owl_send_alert "【CronOwl 恢复】HTTP 探活已恢复
- 主机：${OWL_HOST_NAME}
- 时间：$(owl_ts)
- 所有目标恢复正常。"
fi
exit 0