#!/usr/bin/env bash
# agent-patrol-smoke.sh — offline smoke test for optional Agent background patrol.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/state"

cat > "$TMP/fake-agent.sh" <<'SH'
#!/usr/bin/env bash
cat >/dev/null
if [ -n "${FAKE_ERR:-}" ]; then printf '%s\n' "$FAKE_ERR" >&2; fi
if [ -n "${FAKE_RC:-}" ]; then exit "$FAKE_RC"; fi
printf '%s\n' "${FAKE_OUT:-SILENT}"
SH
chmod +x "$TMP/fake-agent.sh"

cat > "$TMP/cronowl.env" <<EOF
OWL_HOST_NAME="edge-01.example.com"
OWL_ROLE="edge"
OWL_STATE_DIR="$TMP/state"
OWL_LOG="$TMP/cronowl.log"
OWL_SITE_CONFIG="$TMP/site.conf"
ALERT_DRY_RUN="1"
OWL_AGENT_CMD="$TMP/fake-agent.sh"
OWL_AGENT_TIMEOUT="10"
OWL_AGENT_COOLDOWN="3600"
EOF
export OWL_CONFIG="$TMP/cronowl.env"

echo "[1/5] silent patrol"
OUT=$(FAKE_OUT=SILENT bash "$ROOT/agent/patrol.sh")
printf '%s' "$OUT" | grep -q 'AGENT_PATROL status=PASS result=silent'
jq -e '.status == "PASS"' "$TMP/state/agent_patrol.json" >/dev/null

echo "[2/5] actionable patrol sends plain-language alert"
OUT=$(FAKE_OUT=$'【CronOwl Agent 巡检】\n- 哪里：edge-01 磁盘\n- 什么时候：2026-12-20 21:00:03\n- 发现：根分区 91%\n- 建议：清理日志并扩容' bash "$ROOT/agent/patrol.sh")
printf '%s' "$OUT" | grep -q 'AGENT_PATROL status=WARN'
printf '%s' "$OUT" | grep -q '哪里：edge-01 磁盘'
jq -e '.status == "WARN"' "$TMP/state/agent_patrol.json" >/dev/null

echo "[3/5] duplicate message is suppressed"
OUT=$(FAKE_OUT=$'【CronOwl Agent 巡检】\n- 哪里：edge-01 磁盘\n- 什么时候：2026-12-20 21:00:03\n- 发现：根分区 91%\n- 建议：清理日志并扩容' bash "$ROOT/agent/patrol.sh")
printf '%s' "$OUT" | grep -q 'AGENT_PATROL action=suppressed'

echo "[4/5] agent failure alerts and exits non-zero"
set +e
OUT=$(FAKE_RC=1 FAKE_ERR='login required' bash "$ROOT/agent/patrol.sh" 2>&1)
rc=$?
set -e
[ "$rc" -eq 1 ]
printf '%s' "$OUT" | grep -q 'Agent 后台巡检未完成'
printf '%s' "$OUT" | grep -q 'login required'

echo "[5/5] DRY=1 previews without overwriting state"
before=$(cat "$TMP/state/agent_patrol.json")
OUT=$(DRY=1 FAKE_OUT=$'【CronOwl Agent 巡检】\n- 哪里：edge-01 测试\n- 建议：人工确认' bash "$ROOT/agent/patrol.sh")
printf '%s' "$OUT" | grep -q '哪里：edge-01 测试'
after=$(cat "$TMP/state/agent_patrol.json")
[ "$before" = "$after" ]

echo "AGENT_PATROL_SMOKE_OK"