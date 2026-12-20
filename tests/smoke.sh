#!/usr/bin/env bash
# smoke.sh — offline-friendly smoke tests (requires bash, curl, jq, python3, gzip).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP=$(mktemp -d)
SERVER_PID=""
cleanup() { [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null || true; rm -rf "$TMP"; }
trap cleanup EXIT

echo "[1/5] bash -n"
while IFS= read -r -d '' f; do
  bash -n "$f"
done < <(find "$ROOT/lib" "$ROOT/checks" "$ROOT/digest" "$ROOT/tests" -name '*.sh' -print0)
bash -n "$ROOT/install.sh"

echo "[2/5] start local test HTTP server"
PORT=18765
python3 -m http.server "$PORT" --bind 127.0.0.1 >"$TMP/http.log" 2>&1 &
SERVER_PID=$!
sleep 1
curl -fsS "http://127.0.0.1:$PORT/" >/dev/null

echo "[3/5] alert dry-run"
OUT=$(ALERT_DRY_RUN=1 OWL_STATE_DIR="$TMP/state" OWL_LOG="$TMP/cronowl.log" \
  bash "$ROOT/lib/alert.sh" --test "smoke test")
grep -q 'smoke test' <<<"$OUT"

echo "[4/5] http + peer + backup checks"
gzip -c > "$TMP/backup-20260101.sql.gz" <<<"sample"
export OWL_STATE_DIR="$TMP/state" OWL_LOG="$TMP/cronowl.log" ALERT_DRY_RUN=1
export OWL_SITE_CONFIG="$TMP/site.conf"
cat > "$OWL_SITE_CONFIG" <<EOF
HTTP_TARGETS="local|http://127.0.0.1:${PORT}/|200|1.5"
CERT_TARGETS=""
BACKUP_TARGETS="db|$TMP/backup-*.sql.gz|90|120|1"
PEER_NAME="local-peer"
PEER_URL="http://127.0.0.1:${PORT}/"
PEER_EXPECT_CODE="200"
PEER_STREAK_N="2"
EOF
bash "$ROOT/checks/http-probe.sh" > "$TMP/http-probe.out"
grep -q 'HTTP_PROBE status=PASS' < "$TMP/http-probe.out"
bash "$ROOT/checks/peer-watch.sh" > "$TMP/peer-watch.out"
grep -q 'PEER_WATCH status=PASS' < "$TMP/peer-watch.out"
bash "$ROOT/checks/backup-freshness.sh" > "$TMP/backup-check.out"
grep -q 'BACKUP_CHECK status=PASS' < "$TMP/backup-check.out"

echo "[5/5] digest and failure path"
bash "$ROOT/digest/daily.sh" > "$TMP/daily.out"
grep -q '整体：PASS' < "$TMP/daily.out"
if grep -q 'Agent 巡检' < "$TMP/daily.out"; then
  echo "unexpected optional Agent line in digest while disabled" >&2
  exit 1
fi
cat > "$OWL_SITE_CONFIG" <<EOF
HTTP_TARGETS="broken|http://127.0.0.1:${PORT}/|204|1.5"
CERT_TARGETS=""
BACKUP_TARGETS=""
EOF
set +e
OUT=$(bash "$ROOT/checks/http-probe.sh" 2>&1)
rc=$?
set -e
[ "$rc" -eq 1 ]
grep -q 'HTTP_PROBE status=FAIL' <<<"$OUT"
grep -q 'HTTP 探活失败' <<<"$OUT"
echo "SMOKE_OK"