#!/usr/bin/env bash
# cert-check.sh — check TLS certificate expiry for configured domains.
# Config: CERT_TARGETS lines: domain|port|warn_days|fail_days

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"
owl_load_site
owl_require_cmd openssl jq || exit 2
owl_init_state_dir || exit 2

if [ -z "${CERT_TARGETS:-}" ]; then
  echo "CERT_TARGETS is empty; configure $OWL_SITE_CONFIG" >&2
  exit 2
fi

checks='[]'
nf=0; nw=0
failed_names=""
while IFS='|' read -r domain port warn fail; do
  domain="${domain#"${domain%%[![:space:]]*}"}"; domain="${domain%"${domain##*[![:space:]]}"}"
  [ -z "$domain" ] && continue
  case "$domain" in \#*) continue ;; esac
  port="${port:-443}"; warn="${warn:-21}"; fail="${fail:-7}"
  end=$(openssl s_client -servername "$domain" -connect "${domain}:${port}" -verify_return_error </dev/null 2>/dev/null \
    | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2- || true)
  days=-1
  if [ -n "$end" ]; then
    end_epoch=$(date -d "$end" +%s 2>/dev/null || echo 0)
    now_epoch=$(date +%s)
    days=$(( (end_epoch - now_epoch) / 86400 ))
  fi
  if [ "$days" -lt 0 ]; then
    st=FAIL; val="$domain handshake-or-parse-failed"
  elif [ "$days" -lt "$fail" ]; then
    st=FAIL; val="$domain remaining=${days}d (<${fail}d)"
  elif [ "$days" -lt "$warn" ]; then
    st=WARN; val="$domain remaining=${days}d (<${warn}d)"
  else
    st=PASS; val="$domain remaining=${days}d"
  fi
  case "$st" in FAIL) nf=$((nf+1)); failed_names="$failed_names $domain" ;; WARN) nw=$((nw+1)) ;; esac
  checks=$(jq --arg id "$domain" --arg st "$st" --arg val "$val" \
    '. + [{id:$id,status:$st,value:$val}]' <<<"$checks")
  owl_log "CERT_CHECK $st $val"
done <<< "$CERT_TARGETS"

if [ "$nf" -gt 0 ]; then overall=FAIL; elif [ "$nw" -gt 0 ]; then overall=WARN; else overall=PASS; fi
owl_write_state cert_check.json "$overall" "$checks" "fail=$nf warn=$nw"
echo "CERT_CHECK status=$overall fail=$nf warn=$nw"
if [ "$nf" -gt 0 ] && owl_cooldown_ok cert_check 3600; then
  msg="【CronOwl 告警】TLS 证书异常
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 时间：$(owl_ts)
- 异常域名：${failed_names# }
- 详情：$(jq -r '.checks[] | select(.status=="FAIL") | .value' "$OWL_STATE_DIR/cert_check.json" | head -n 8)
- 处理：检查证书链、续期任务和 80/443 验证路径；不要等到最后一天。"
  owl_send_alert "$msg" && owl_cooldown_mark cert_check
fi
[ "$nf" -gt 0 ] && exit 1 || exit 0