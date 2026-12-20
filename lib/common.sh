#!/usr/bin/env bash
# common.sh — shared configuration, logging, cooldown and state helpers
# All checks source this file after resolving OWL_ROOT.

set -uo pipefail

OWL_ROOT="${OWL_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
OWL_CONFIG="${OWL_CONFIG:-/etc/cronowl/cronowl.env}"
if [ -f "$OWL_CONFIG" ]; then
  # Configuration files are trusted, root-owned shell files.
  # shellcheck disable=SC1090
  . "$OWL_CONFIG"
fi

OWL_STATE_DIR="${OWL_STATE_DIR:-/var/lib/cronowl}"
OWL_LOG="${OWL_LOG:-/var/log/cronowl.log}"
OWL_HOST_NAME="${OWL_HOST_NAME:-$(hostname 2>/dev/null || echo unknown)}"
OWL_ROLE="${OWL_ROLE:-standalone}"
OWL_SITE_CONFIG="${OWL_SITE_CONFIG:-$(dirname "$OWL_CONFIG")/site.conf}"

owl_ts() { date '+%F %T'; }

owl_log() {
  local line
  line="[$(owl_ts)] $*"
  if { [ -d "$(dirname "$OWL_LOG")" ] && [ -w "$(dirname "$OWL_LOG")" ]; } 2>/dev/null || [ -w "$OWL_LOG" ] 2>/dev/null; then
    mkdir -p "$(dirname "$OWL_LOG")" 2>/dev/null || true
    printf '%s\n' "$line" >> "$OWL_LOG" 2>/dev/null || printf '%s\n' "$line" >&2
  else
    printf '%s\n' "$line" >&2
  fi
}

owl_load_site() {
  if [ -f "$OWL_SITE_CONFIG" ]; then
    # site.conf is a trusted, root-owned shell file containing targets/thresholds.
    # shellcheck disable=SC1090
    . "$OWL_SITE_CONFIG"
  fi
}

owl_require_cmd() {
  local c
  for c in "$@"; do
    if ! command -v "$c" >/dev/null 2>&1; then
      echo "missing dependency: $c" >&2
      return 1
    fi
  done
}

owl_init_state_dir() {
  mkdir -p "$OWL_STATE_DIR" || {
    echo "cannot create state dir: $OWL_STATE_DIR" >&2
    return 1
  }
}

# Cooldown helpers: return 0 when an alert may be sent, 1 during suppression.
owl_cooldown_ok() {
  local key="${1//[^A-Za-z0-9_.-]/_}" seconds="${2:-1800}" file now last
  file="$OWL_STATE_DIR/cooldown_${key}"
  now=$(date +%s)
  last=$(cat "$file" 2>/dev/null || echo 0)
  case "$last" in ''|*[!0-9]*) last=0 ;; esac
  [ $((now - last)) -ge "$seconds" ]
}

owl_cooldown_mark() {
  local key="${1//[^A-Za-z0-9_.-]/_}"
  mkdir -p "$OWL_STATE_DIR" 2>/dev/null || true
  date +%s > "$OWL_STATE_DIR/cooldown_${key}"
}

owl_send_alert() {
  local text="$1"
  if [ -f "$OWL_ROOT/lib/alert.sh" ]; then
    ( . "$OWL_ROOT/lib/alert.sh"; send_alert "$text" )
  else
    owl_log "ALERT_FALLBACK $(printf '%s' "$text" | head -n 1)"
    printf '%s\n' "$text"
  fi
}

# Write a compact state JSON file. $3 must be a valid JSON array.
owl_write_state() {
  local file="$OWL_STATE_DIR/$1" status="$2" checks_json="$3" summary="${4:-}"
  local tmp="$file.tmp.$$"
  mkdir -p "$OWL_STATE_DIR" 2>/dev/null || return 1
  jq -n --arg ts "$(owl_ts)" --arg host "$OWL_HOST_NAME" --arg role "$OWL_ROLE" \
        --arg status "$status" --arg summary "$summary" \
        --argjson checks "$checks_json" \
        '{ts:$ts, host:$host, role:$role, status:$status, summary:$summary, checks:$checks}' \
        > "$tmp" && mv -f "$tmp" "$file"
}