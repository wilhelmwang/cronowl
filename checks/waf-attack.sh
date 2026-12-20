#!/usr/bin/env bash
# waf-attack.sh — SafeLine (雷池) WAF attack log monitor with plain-language triage (v0.3)
#
# Read-only: queries SafeLine's PostgreSQL attack log table through `docker exec psql`.
# It never changes WAF rules, blocks IPs, or edits SafeLine configuration.
#
# Behavior:
#   - first run records only max(id) baseline; historical attacks are never replayed
#   - later runs aggregate new attacks after the saved offset
#   - alerts are batched: at most one message per WAF_MIN_INTERVAL seconds; during the
#     quiet window the offset is NOT advanced, so attacks accumulate into the next alert
#   - three human-language branches: all blocked / partial unblocked / none blocked
#   - offset advances only after the alert is sent successfully; failed sends retry next run
#   - database read failure raises a cooldown-limited alert instead of failing silently
#
# Usage:
#   checks/waf-attack.sh
#   DRY=1 WAF_FROM_ID=0 checks/waf-attack.sh          # preview without state changes
#   DRY=1 WAF_FROM_ID=109 OWL_STATE_DIR=/tmp/waf-drill checks/waf-attack.sh
#
# Config env:
#   WAF_DOCKER (default: docker), WAF_PG_CONTAINER (safeline-pg)
#   WAF_PG_USER (safeline-ce), WAF_PG_DB (safeline-ce)
#   WAF_MIN_INTERVAL (1800), WAF_VOLUME_REMIND (200), WAF_FAIL_COOLDOWN (3600)
#   WAF_FROM_ID (optional drill override), WAF_FORCE=1 (bypass batching window)
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"

WAF_DOCKER="${WAF_DOCKER:-docker}"
WAF_PG_CONTAINER="${WAF_PG_CONTAINER:-safeline-pg}"
WAF_PG_USER="${WAF_PG_USER:-safeline-ce}"
WAF_PG_DB="${WAF_PG_DB:-safeline-ce}"
WAF_MIN_INTERVAL="${WAF_MIN_INTERVAL:-1800}"
WAF_VOLUME_REMIND="${WAF_VOLUME_REMIND:-200}"
WAF_FAIL_COOLDOWN="${WAF_FAIL_COOLDOWN:-3600}"
case "$WAF_MIN_INTERVAL" in ''|*[!0-9]*) WAF_MIN_INTERVAL=1800 ;; esac
case "$WAF_VOLUME_REMIND" in ''|*[!0-9]*) WAF_VOLUME_REMIND=200 ;; esac
case "$WAF_FAIL_COOLDOWN" in ''|*[!0-9]*) WAF_FAIL_COOLDOWN=3600 ;; esac

owl_require_cmd jq flock "$WAF_DOCKER" || exit 2
owl_init_state_dir || exit 2

exec 9>"$OWL_STATE_DIR/waf_attack.lock"
flock -n 9 || exit 0

PSQL=("$WAF_DOCKER" exec "$WAF_PG_CONTAINER" psql -U "$WAF_PG_USER" -d "$WAF_PG_DB" -At -F '|')
q() { "${PSQL[@]}" -c "$1" 2>/dev/null; }

now=$(date +%s)
ts=$(date '+%F %T')
OFF="$OWL_STATE_DIR/waf_attack.offset"
LASTF="$OWL_STATE_DIR/waf_attack.last"

country_cn() {
  case "$1" in
    US) echo "美国" ;; CN) echo "中国" ;; HK) echo "中国香港" ;; TW) echo "中国台湾" ;;
    AU) echo "澳大利亚" ;; NL) echo "荷兰" ;; DE) echo "德国" ;; GB) echo "英国" ;;
    FR) echo "法国" ;; JP) echo "日本" ;; KR) echo "韩国" ;; SG) echo "新加坡" ;;
    RU) echo "俄罗斯" ;; CA) echo "加拿大" ;; IN) echo "印度" ;; BR) echo "巴西" ;;
    TR) echo "土耳其" ;; ID) echo "印度尼西亚" ;; VN) echo "越南" ;; UA) echo "乌克兰" ;;
    SE) echo "瑞典" ;; FI) echo "芬兰" ;; CH) echo "瑞士" ;; IT) echo "意大利" ;;
    ES) echo "西班牙" ;; PL) echo "波兰" ;; RO) echo "罗马尼亚" ;; BG) echo "保加利亚" ;;
    CZ) echo "捷克" ;; IR) echo "伊朗" ;; PK) echo "巴基斯坦" ;; BD) echo "孟加拉国" ;;
    TH) echo "泰国" ;; MY) echo "马来西亚" ;; PH) echo "菲律宾" ;; MX) echo "墨西哥" ;;
    AR) echo "阿根廷" ;; ZA) echo "南非" ;; EG) echo "埃及" ;; NG) echo "尼日利亚" ;;
    ""|"?") echo "未知地区" ;; *) echo "$1" ;;
  esac
}

waf_fail_alert() {
  local reason="$1" detail="$2" msg
  msg="【CronOwl 告警】WAF 攻击日志读取失败
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 时间：$(owl_ts)
- 原因：${detail}
- 处理：确认 WAF 容器（${WAF_PG_CONTAINER}）在运行、数据库 ${WAF_PG_DB} 与表 mgt_detect_log_basic 未变化；修复前本轮没有 WAF 攻击监测结论。"
  owl_log "WAF_ATTACK_FAIL ${reason}"
  echo "WAF_ATTACK status=FAIL reason=${reason}"
  if [ "${DRY:-0}" = "1" ]; then
    printf '%s\n' "$msg"
    return 1
  fi
  owl_write_state waf_attack.json FAIL "$(jq -n --arg st FAIL --arg v "$reason" '[{id:"waf-attack",status:$st,value:$v}]')" "read_failed"
  if owl_cooldown_ok waf_attack_fail "$WAF_FAIL_COOLDOWN"; then
    owl_send_alert "$msg" && owl_cooldown_mark waf_attack_fail
  fi
  return 1
}

# ---------- Determine starting offset ----------
last=""
if [ -n "${WAF_FROM_ID:-}" ]; then
  case "$WAF_FROM_ID" in
    *[!0-9]*)
      echo "WAF_FROM_ID must be a non-negative integer" >&2
      exit 2
      ;;
    *) last="$WAF_FROM_ID" ;;
  esac
elif [ -f "$OFF" ]; then
  last=$(cat "$OFF" 2>/dev/null || true)
  case "$last" in ''|*[!0-9]*) last="" ;; esac
fi

# ---------- First run: record baseline only ----------
if [ -z "$last" ]; then
  maxid=$(q "SELECT COALESCE(max(id),0) FROM mgt_detect_log_basic;" | head -n 1 | tr -d '[:space:]')
  case "$maxid" in
    ''|*[!0-9]*) waf_fail_alert "baseline_query_failed" "无法查询 WAF 攻击日志数据库，尚未建立攻击基线" ; exit 1 ;;
  esac
  if [ "${DRY:-0}" = "1" ]; then
    echo "WAF_ATTACK status=DRY baseline=$maxid (no state written)"
    exit 0
  fi
  printf '%s\n' "$maxid" > "$OFF"
  printf '%s\n' "$now" > "$LASTF"
  owl_log "WAF_ATTACK_INIT baseline=$maxid（历史攻击不补推）"
  echo "WAF_ATTACK status=INIT baseline=$maxid"
  exit 0
fi

# ---------- Aggregate new attacks ----------
sum=$(q "SELECT count(*), COALESCE(max(id),0), COALESCE(sum(CASE WHEN action=1 THEN 1 ELSE 0 END),0), COALESCE(min(created_at),0), COALESCE(max(created_at),0) FROM mgt_detect_log_basic WHERE id > $last;")
case "$sum" in
  ''|*[!0-9|]*)
    waf_fail_alert "query_failed" "无法查询 id > ${last} 的新增攻击记录；攻击位点未推进，下一轮会重试"
    exit 1
    ;;
esac
IFS='|' read -r total maxid blocked min_ts max_ts <<< "$sum"
for n in "$total" "$maxid" "$blocked" "$min_ts" "$max_ts"; do
  case "$n" in ''|*[!0-9]*) waf_fail_alert "bad_query_result" "WAF 攻击日志查询返回了未预期的数据格式" ; exit 1 ;; esac
done
if [ "$total" -le 0 ]; then
  echo "WAF_ATTACK status=PASS new=0"
  exit 0
fi

last_alert=$(cat "$LASTF" 2>/dev/null || echo 0)
case "$last_alert" in ''|*[!0-9]*) last_alert=0 ;; esac
if [ "${WAF_FORCE:-0}" != "1" ] && [ "${DRY:-0}" != "1" ] && [ $((now - last_alert)) -lt "$WAF_MIN_INTERVAL" ]; then
  owl_log "WAF_ATTACK_BUFFERED total=$total maxid=$maxid（静默窗口内，攒批）"
  echo "WAF_ATTACK status=BUFFERED new=${total} maxid=${maxid}"
  exit 0
fi

ips=$(q "SELECT src_ip || '|' || COALESCE(NULLIF(country,''),'?') || '|' || count(*)::text FROM mgt_detect_log_basic WHERE id > $last AND id <= $maxid GROUP BY src_ip, country ORDER BY count(*) DESC LIMIT 3;")
types=$(q "SELECT CASE
    WHEN rule_id = 'm_sqli' THEN 'SQL 注入'
    WHEN rule_id = 'm_xss' THEN '跨站脚本(XSS)'
    WHEN rule_id = 'm_cmd_injection' THEN '命令注入'
    WHEN rule_id = 'm_php_code_injection' THEN 'PHP 代码注入'
    WHEN rule_id LIKE 'm_rule/%' THEN '敏感路径/漏洞扫描'
    ELSE '其他攻击' END AS k, count(*)::text
  FROM mgt_detect_log_basic WHERE id > $last AND id <= $maxid GROUP BY 1 ORDER BY count(*) DESC LIMIT 3;")
paths=$(q "SELECT replace(replace(left(coalesce(url_path,''),50), '|', ' '), chr(10), ' ') || '|' || count(*)::text FROM mgt_detect_log_basic WHERE id > $last AND id <= $maxid GROUP BY 1 ORDER BY count(*) DESC LIMIT 2;")

ip_txt=""
while IFS='|' read -r ip cc cnt; do
  [ -z "$ip" ] && continue
  [ -n "$ip_txt" ] && ip_txt="$ip_txt、"
  ip_txt="${ip_txt}${ip}（$(country_cn "$cc")，${cnt} 次）"
done <<< "$ips"

type_txt=""
while IFS='|' read -r k cnt; do
  [ -z "$k" ] && continue
  [ -n "$type_txt" ] && type_txt="$type_txt、"
  type_txt="${type_txt}${k} ${cnt} 次"
done <<< "$types"

path_txt=""
while IFS='|' read -r p cnt; do
  [ -z "$p" ] && continue
  [ -n "$path_txt" ] && path_txt="$path_txt、"
  path_txt="${path_txt}${p}（${cnt} 次）"
done <<< "$paths"
[ -z "$path_txt" ] && path_txt="（读不到路径）"

unblocked=$((total - blocked))
if [ "$min_ts" -gt 0 ]; then
  t1=$(date -d "@$min_ts" '+%m-%d %H:%M' 2>/dev/null || echo "$ts")
else
  t1="$ts"
fi
if [ "$max_ts" -gt 0 ]; then
  t2=$(date -d "@$max_ts" '+%m-%d %H:%M' 2>/dev/null || echo "$ts")
else
  t2="$ts"
fi
if [ "$t1" = "$t2" ]; then when="$t1"; else when="$t1 ~ $t2"; fi

if [ "$unblocked" -le 0 ]; then
  title="【CronOwl 安全告警】网站被扫描攻击，WAF 已全部拦住"
  impact="${blocked} 次全部被拦住，没有进到后端。这类扫描每天都有，多为自动化工具在探测，不用慌"
  action="一般不用处理。想看详情登录 WAF 后台「攻击日志」，按来源 IP 或路径搜索即可；如果同一 IP 反复出现，考虑在 WAF 或防火墙临时封禁。"
elif [ "$blocked" -le 0 ]; then
  title="【CronOwl 安全告警】网站遭到攻击，WAF 一次都没拦住"
  impact="${total} 次攻击全都没有拦截（放行或仅记录），可能已经打到后端，需要马上确认"
  action="立刻登录 WAF 后台 → 攻击日志，确认这些请求是否成功、后端有没有异常；必要时先封禁来源 IP，并检查对应接口和 WAF 规则。"
else
  title="【CronOwl 安全告警】网站遭到攻击，WAF 有 ${unblocked} 次没拦住"
  impact="其中 ${blocked} 次已拦住，${unblocked} 次没有拦截（放行或仅记录），需要确认是误报还是真被打进来了"
  action="登录 WAF 后台 → 攻击日志，筛选「已放行/仅记录」逐条查看；确认是误报就调整规则，是真攻击就封禁来源 IP 并排查后端日志。"
fi

msg="${title}
- 主机：${OWL_HOST_NAME}（${OWL_ROLE}）
- 时间：${when}
- 新增攻击：${total} 次（已拦截 ${blocked} 次，未拦截 ${unblocked} 次）
- 来源 Top3：${ip_txt:-未知}
- 类型 Top3：${type_txt:-未知}
- 目标路径 Top2：${path_txt}
- 影响：${impact}
- 处理：${action}"
if [ "$total" -ge "$WAF_VOLUME_REMIND" ]; then
  msg="${msg}
- 批量提醒：这一批数量偏多（${total} 次），可能正在被批量扫描，建议抽空看一眼 WAF 后台。"
fi

if [ "${DRY:-0}" = "1" ]; then
  printf '%s\n' "$msg"
  exit 0
fi

if owl_send_alert "$msg"; then
  printf '%s\n' "$maxid" > "$OFF"
  printf '%s\n' "$now" > "$LASTF"
  if [ "$unblocked" -gt 0 ]; then st=WARN; else st=PASS; fi
  owl_write_state waf_attack.json "$st" "$(jq -n --arg st "$st" --arg v "total=$total blocked=$blocked unblocked=$unblocked" '[{id:"waf-attack",status:$st,value:$v}]')" "blocked=$blocked unblocked=$unblocked"
  owl_log "WAF_ATTACK total=$total blocked=$blocked unblocked=$unblocked maxid=$maxid SENT"
  echo "WAF_ATTACK status=SENT new=$total blocked=$blocked unblocked=$unblocked maxid=$maxid"
else
  owl_log "WAF_ATTACK total=$total maxid=$maxid ALERT_FAIL（offset 不推进，下一轮重试）"
  echo "WAF_ATTACK status=FAIL reason=alert_failed maxid=$maxid" >&2
  exit 1
fi
exit 0