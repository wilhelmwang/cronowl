#!/usr/bin/env bash
# alert.sh — unified alert egress.
#
# Supported channels:
#   1. WeCom app: WECOM_CORPID + WECOM_SECRET + WECOM_AGENTID
#   2. Webhook: ALERT_WEBHOOK (WeCom group bot / Feishu / DingTalk / generic JSON)
#   3. Dry run: no credentials or ALERT_DRY_RUN=1 -> print to stdout, never send
#
# Usage:
#   . lib/alert.sh; send_alert "multi-line text"
#   lib/alert.sh --test "hello"

OWL_ALERT_CONFIG="${OWL_CONFIG:-/etc/cronowl/cronowl.env}"
if [ -f "$OWL_ALERT_CONFIG" ]; then
  # shellcheck disable=SC1090
  . "$OWL_ALERT_CONFIG"
fi
OWL_STATE_DIR="${OWL_STATE_DIR:-/var/lib/cronowl}"
OWL_LOG="${OWL_LOG:-/var/log/cronowl.log}"
OWL_ALERT_LOG="${OWL_ALERT_LOG:-$OWL_LOG}"
OWL_TOKEN_FILE="$OWL_STATE_DIR/wecom_token.json"
OWL_WECOM_API="https://qyapi.weixin.qq.com/cgi-bin"

_owl_alert_ts() { date '+%F %T'; }
_owl_alert_log() {
  mkdir -p "$(dirname "$OWL_ALERT_LOG")" 2>/dev/null || true
  echo "[$(_owl_alert_ts)] $*" >> "$OWL_ALERT_LOG" 2>/dev/null || true
}

_owl_alert_mode() {
  if [ "${ALERT_DRY_RUN:-0}" = "1" ]; then echo dry; return; fi
  if [ -n "${WECOM_CORPID:-}" ] && [ -n "${WECOM_SECRET:-}" ] && [ -n "${WECOM_AGENTID:-}" ]; then
    echo app; return
  fi
  case "${ALERT_WEBHOOK:-}" in
    *qyapi.weixin.qq.com*) echo hook_wecom ;;
    *open.feishu.cn*|*larksuite.com*) echo hook_feishu ;;
    *oapi.dingtalk.com*) echo hook_ding ;;
    "") echo dry ;;
    *) echo hook_generic ;;
  esac
}

_owl_wecom_token() {
  local now exp tok resp life
  now=$(date +%s)
  if [ -f "$OWL_TOKEN_FILE" ]; then
    tok=$(jq -r '.token // ""' "$OWL_TOKEN_FILE" 2>/dev/null || true)
    exp=$(jq -r '.exp // 0' "$OWL_TOKEN_FILE" 2>/dev/null || echo 0)
    if [ -n "$tok" ] && [ "${exp:-0}" -gt $((now + 300)) ]; then
      printf '%s' "$tok"; return 0
    fi
  fi
  resp=$(curl -4 -s -m 10 -G "$OWL_WECOM_API/gettoken" \
    --data-urlencode "corpid=${WECOM_CORPID}" \
    --data-urlencode "corpsecret=${WECOM_SECRET}" 2>/dev/null || true)
  tok=$(printf '%s' "$resp" | jq -r '.access_token // ""' 2>/dev/null || true)
  life=$(printf '%s' "$resp" | jq -r '.expires_in // 0' 2>/dev/null || echo 0)
  if [ -z "$tok" ] || [ "$tok" = "null" ]; then
    _owl_alert_log "WECOM_TOKEN_FAIL resp=$(printf '%s' "$resp" | head -c 200)"
    return 1
  fi
  mkdir -p "$(dirname "$OWL_TOKEN_FILE")" 2>/dev/null || true
  printf '{"token":"%s","exp":%d}\n' "$tok" $((now + life)) > "$OWL_TOKEN_FILE.tmp" && \
    mv "$OWL_TOKEN_FILE.tmp" "$OWL_TOKEN_FILE"
  chmod 600 "$OWL_TOKEN_FILE" 2>/dev/null || true
  printf '%s' "$tok"
}

_owl_wecom_app_send() {
  local text="$1" tok resp payload
  tok=$(_owl_wecom_token) || return 1
  payload=$(jq -n --arg t "$text" --arg u "${WECOM_TOUSER:-@all}" --argjson a "${WECOM_AGENTID}" \
    '{touser:$u,msgtype:"text",agentid:$a,text:{content:$t},safe:0}')
  resp=$(curl -4 -s -m 10 -H 'Content-Type: application/json' -d "$payload" \
    "$OWL_WECOM_API/message/send?access_token=$tok" 2>/dev/null || true)
  if printf '%s' "$resp" | grep -q '"errcode":0'; then
    _owl_alert_log "ALERT_OK mode=wecom_app"
    return 0
  fi
  # Cached token may have expired: clear once and retry.
  if printf '%s' "$resp" | grep -qE '"errcode":(40014|42001)'; then
    rm -f "$OWL_TOKEN_FILE"
    tok=$(_owl_wecom_token) || return 1
    resp=$(curl -4 -s -m 10 -H 'Content-Type: application/json' -d "$payload" \
      "$OWL_WECOM_API/message/send?access_token=$tok" 2>/dev/null || true)
    if printf '%s' "$resp" | grep -q '"errcode":0'; then
      _owl_alert_log "ALERT_OK mode=wecom_app(retry)"
      return 0
    fi
  fi
  _owl_alert_log "ALERT_BAD mode=wecom_app resp=$(printf '%s' "$resp" | head -c 200)"
  return 1
}

send_alert() {
  local text="${1:-}" mode payload resp rc
  mode=$(_owl_alert_mode)
  if [ "$mode" = "dry" ]; then
    _owl_alert_log "ALERT_DRY $(printf '%s' "$text" | head -n 1)"
    printf '%s\n' "$text"
    return 0
  fi
  # Keep payloads within a safe size for chat webhooks.
  text="${text:0:1800}"
  case "$mode" in
    app) _owl_wecom_app_send "$text"; return $? ;;
    hook_feishu) payload=$(jq -n --arg t "$text" '{msg_type:"text",content:{text:$t}}') ;;
    *)           payload=$(jq -n --arg t "$text" '{msgtype:"text",text:{content:$t}}') ;;
  esac
  resp=$(curl -s -m 8 -H 'Content-Type: application/json' -d "$payload" "${ALERT_WEBHOOK}" 2>/dev/null)
  rc=$?
  if [ "$rc" -ne 0 ]; then
    _owl_alert_log "ALERT_FAIL mode=$mode curl_rc=$rc"
    return 1
  fi
  if printf '%s' "$resp" | grep -qE '"errcode":0|"code":0|"StatusCode":0'; then
    _owl_alert_log "ALERT_OK mode=$mode"
    return 0
  fi
  _owl_alert_log "ALERT_BAD mode=$mode resp=$(printf '%s' "$resp" | head -c 200)"
  return 1
}

if [ "${1:-}" = "--test" ]; then
  ALERT_DRY_RUN="${ALERT_DRY_RUN:-1}" send_alert "${2:-CronOwl test message}"
  exit $?
fi