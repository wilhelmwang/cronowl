#!/usr/bin/env bash
# waf-attack-smoke.sh — offline smoke test for the SafeLine WAF attack monitor.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/state"

cat > "$TMP/fake-docker.sh" <<'SH'
#!/usr/bin/env bash
if [ "${FAKE_WAF_FAIL:-0}" = "1" ]; then exit 1; fi
sql=""
for a in "$@"; do sql="$a"; done
case "$sql" in
  *"COALESCE(max(id),0) FROM mgt_detect_log_basic"*)
    printf '%s\n' "${FAKE_BASELINE:-114}"
    ;;
  *"count(*), COALESCE(max(id)"*)
    printf '%s\n' "${FAKE_SUM:-12|120|12|1766200200|1766202000}"
    ;;
  *"GROUP BY src_ip"*)
    printf '%s\n' "${FAKE_IPS:-203.0.113.10|US|7
198.51.100.7|DE|4
192.0.2.25|SG|1}"
    ;;
  *"m_sqli"*)
    printf '%s\n' "${FAKE_TYPES:-SQL 注入|5
跨站脚本(XSS)|4
敏感路径/漏洞扫描|3}"
    ;;
  *"url_path"*)
    printf '%s\n' "${FAKE_PATHS:-/api/login|6
/wp-login.php|4}"
    ;;
  *)
    exit 1
    ;;
esac
SH
chmod +x "$TMP/fake-docker.sh"

cat > "$TMP/cronowl.env" <<EOF
OWL_HOST_NAME="edge-01.example.com"
OWL_ROLE="edge"
OWL_STATE_DIR="$TMP/state"
OWL_LOG="$TMP/cronowl.log"
OWL_SITE_CONFIG="$TMP/site.conf"
ALERT_DRY_RUN="1"
WAF_DOCKER="$TMP/fake-docker.sh"
WAF_MIN_INTERVAL="1800"
WAF_VOLUME_REMIND="200"
EOF
export OWL_CONFIG="$TMP/cronowl.env"

echo "[1/6] first run records baseline only"
OUT=$(bash "$ROOT/checks/waf-attack.sh")
grep -q 'WAF_ATTACK status=INIT baseline=114' <<<"$OUT"
[ "$(cat "$TMP/state/waf_attack.offset")" = "114" ]
[ ! -f "$TMP/state/waf_attack.json" ]

echo "[2/6] attacks inside quiet window are buffered without advancing offset"
date +%s > "$TMP/state/waf_attack.last"
OUT=$(FAKE_SUM='12|120|12|1766200200|1766202000' bash "$ROOT/checks/waf-attack.sh")
grep -q 'WAF_ATTACK status=BUFFERED new=12 maxid=120' <<<"$OUT"
[ "$(cat "$TMP/state/waf_attack.offset")" = "114" ]

echo "[3/6] all-blocked alert is plain-language and advances offset/state"
OUT=$(WAF_FORCE=1 FAKE_SUM='12|120|12|1766200200|1766202000' bash "$ROOT/checks/waf-attack.sh")
grep -q 'WAF 已全部拦住' <<<"$OUT"
grep -q '新增攻击：12 次（已拦截 12 次，未拦截 0 次）' <<<"$OUT"
grep -q '203.0.113.10（美国，7 次）' <<<"$OUT"
grep -q '敏感路径/漏洞扫描 3 次' <<<"$OUT"
grep -q '/api/login（6 次）' <<<"$OUT"
grep -q 'WAF_ATTACK status=SENT new=12 blocked=12 unblocked=0 maxid=120' <<<"$OUT"
[ "$(cat "$TMP/state/waf_attack.offset")" = "120" ]
jq -e '.status == "PASS"' "$TMP/state/waf_attack.json" >/dev/null

echo "[4/6] partial unblocked attack warns and adds volume reminder"
OUT=$(WAF_FORCE=1 FAKE_SUM='250|200|240|1766201000|1766201800' bash "$ROOT/checks/waf-attack.sh")
grep -q 'WAF 有 10 次没拦住' <<<"$OUT"
grep -q '新增攻击：250 次（已拦截 240 次，未拦截 10 次）' <<<"$OUT"
grep -q '批量提醒：这一批数量偏多（250 次）' <<<"$OUT"
[ "$(cat "$TMP/state/waf_attack.offset")" = "200" ]
jq -e '.status == "WARN"' "$TMP/state/waf_attack.json" >/dev/null
OUT=$(bash "$ROOT/digest/daily.sh")
grep -q 'WAF 攻击：WARN' <<<"$OUT"

echo "[5/6] none-blocked branch works in DRY preview without moving state"
offset_before=$(cat "$TMP/state/waf_attack.offset")
state_before=$(cat "$TMP/state/waf_attack.json")
OUT=$(DRY=1 WAF_FROM_ID=200 FAKE_SUM='7|210|0|1766202000|1766202100' bash "$ROOT/checks/waf-attack.sh")
grep -q 'WAF 一次都没拦住' <<<"$OUT"
grep -q '新增攻击：7 次（已拦截 0 次，未拦截 7 次）' <<<"$OUT"
if grep -q 'WAF_ATTACK status=SENT' <<<"$OUT"; then exit 1; fi
[ "$(cat "$TMP/state/waf_attack.offset")" = "$offset_before" ]
[ "$(cat "$TMP/state/waf_attack.json")" = "$state_before" ]

echo "[6/6] database read failure alerts and keeps offset unchanged"
set +e
OUT=$(WAF_FROM_ID=200 FAKE_WAF_FAIL=1 bash "$ROOT/checks/waf-attack.sh" 2>&1)
rc=$?
set -e
[ "$rc" -eq 1 ]
grep -q 'WAF_ATTACK status=FAIL reason=query_failed' <<<"$OUT"
grep -q 'WAF 攻击日志读取失败' <<<"$OUT"
[ "$(cat "$TMP/state/waf_attack.offset")" = "$offset_before" ]
jq -e '.status == "FAIL"' "$TMP/state/waf_attack.json" >/dev/null

echo "WAF_ATTACK_SMOKE_OK"