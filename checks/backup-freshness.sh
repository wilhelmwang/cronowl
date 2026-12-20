#!/usr/bin/env bash
# backup-freshness.sh — verify latest backup age and optional gzip integrity.
# Config: BACKUP_TARGETS lines: name|glob|warn_minutes|fail_minutes|check_gzip

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"
owl_load_site
owl_require_cmd jq || exit 2
owl_init_state_dir || exit 2

if [ -z "${BACKUP_TARGETS:-}" ]; then
  echo "BACKUP_TARGETS is empty; configure $OWL_SITE_CONFIG" >&2
  exit 2
fi

checks='[]'
nf=0; nw=0
bad_names=""
while IFS='|' read -r name pattern warn fail checkgz; do
  name="${name#"${name%%[![:space:]]*}"}"; name="${name%"${name##*[![:space:]]}"}"
  [ -z "$name" ] && continue
  case "$name" in \#*) continue ;; esac
  warn="${warn:-90}"; fail="${fail:-120}"; checkgz="${checkgz:-0}"
  latest=""; latest_epoch=0
  for f in $pattern; do
    [ -f "$f" ] || continue
    m=$(stat -c %Y "$f" 2>/dev/null || echo 0)
    if [ "$m" -gt "$latest_epoch" ]; then latest="$f"; latest_epoch="$m"; fi
  done
  if [ -z "$latest" ]; then
    st=FAIL; val="$name no-backup-file"
  else
    age_min=$(( ($(date +%s) - latest_epoch) / 60 ))
    gz_bad=0
    if [ "$checkgz" = "1" ]; then
      gzip -t "$latest" 2>/dev/null || gz_bad=1
    fi
    if [ "$gz_bad" = "1" ]; then
      st=FAIL; val="$name gzip-integrity-failed age=${age_min}m file=$(basename "$latest")"
    elif [ "$age_min" -gt "$fail" ]; then
      st=FAIL; val="$name age=${age_min}m (>${fail}m) file=$(basename "$latest")"
    elif [ "$age_min" -gt "$warn" ]; then
      st=WARN; val="$name age=${age_min}m (>${warn}m) file=$(basename "$latest")"
    else
      st=PASS; val="$name age=${age_min}m file=$(basename "$latest")"
    fi
  fi
  case "$st" in FAIL) nf=$((nf+1)); bad_names="$bad_names $name" ;; WARN) nw=$((nw+1)) ;; esac
  checks=$(jq --arg id "$name" --arg st "$st" --arg val "$val" \
    '. + [{id:$id,status:$st,value:$val}]' <<<"$checks")
  owl_log "BACKUP_CHECK $st $val"
done <<< "$BACKUP_TARGETS"

if [ "$nf" -gt 0 ]; then overall=FAIL; elif [ "$nw" -gt 0 ]; then overall=WARN; else overall=PASS; fi
owl_write_state backup_freshness.json "$overall" "$checks" "fail=$nf warn=$nw"
echo "BACKUP_CHECK status=$overall fail=$nf warn=$nw"
if [ "$nf" -gt 0 ] && owl_cooldown_ok backup_check 1800; then
  msg="【CronOwl 告警】备份异常或过期
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 时间：$(owl_ts)
- 异常项：${bad_names# }
- 详情：$(jq -r '.checks[] | select(.status=="FAIL") | .value' "$OWL_STATE_DIR/backup_freshness.json" | head -n 8)
- 处理：检查备份任务日志、磁盘空间和 gzip 完整性；先确认有一份可用备份再清理旧文件。"
  owl_send_alert "$msg" && owl_cooldown_mark backup_check
fi
[ "$nf" -gt 0 ] && exit 1 || exit 0