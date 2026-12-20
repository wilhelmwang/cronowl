#!/usr/bin/env bash
# trivy-scan.sh — weekly container image vulnerability scan with noise control (v2)
#
# Behavior:
#   - scans currently running Docker images (HIGH, CRITICAL)
#   - deduplicates by image + unique CVE; splits fixable / unfixed / closed / accepted
#   - alerts only on: new fixable findings, scan failure, first baseline, or >=28-day reminder
#   - writes a prioritized readable report and a JSON state file for week-over-week diff
#
# Usage:
#   checks/trivy-scan.sh             # cron run
#   DRY=1 checks/trivy-scan.sh       # scan + print alert, do not update report/state
#   TEST_MODE=1 checks/trivy-scan.sh # send test alert, do not update state
#
# Config env:
#   TRIVY_BIN (default: trivy), TRIVY_CACHE_DIR (default: /var/lib/trivy)
#   TRIVY_DB_REPOSITORY (optional; use an internal mirror in restricted networks)
#   TRIVY_ACCEPTED_CVES (comma separated CVE IDs), TRIVY_CLOSED_PATTERNS (comma separated image substrings)
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../lib/common.sh
. "$ROOT/lib/common.sh"
owl_load_site
ROLE="${OWL_ROLE:-standalone}"; HOST="${OWL_HOST_NAME:-$(hostname 2>/dev/null || echo host)}"; ALERT="$ROOT/lib/alert.sh"; LOG="${OWL_LOG:-/var/log/cronowl.log}"
REPORT="${TRIVY_REPORT:-$OWL_STATE_DIR/trivy-report-latest.txt}"
ARCHIVE_DIR="${TRIVY_ARCHIVE_DIR:-$OWL_STATE_DIR/trivy-reports}"
STATE="${OWL_STATE_DIR}/trivy_state.json"
ACCEPTED_CVES="${TRIVY_ACCEPTED_CVES:-}"
CLOSED_PATTERNS="${TRIVY_CLOSED_PATTERNS:-}"
TRIVY_BIN="${TRIVY_BIN:-trivy}"
[ -n "${TRIVY_DB_REPOSITORY:-}" ] && export TRIVY_DB_REPOSITORY
CACHE="${TRIVY_CACHE_DIR:-/var/lib/trivy}"
ts() { date '+%F %T'; }
log() { echo "[$(ts)] $*" >> "$LOG" 2>/dev/null || true; }

exec 9>"${TMPDIR:-/tmp}/cronowl-trivy-scan.lock"
flock -n 9 || exit 0

mkdir -p "$OWL_STATE_DIR" "$(dirname "$REPORT")" "$ARCHIVE_DIR"
for c in docker python3 jq timeout "$TRIVY_BIN"; do
  command -v "$c" >/dev/null 2>&1 || { log "TRIVY_MISSING cmd=$c"; echo "missing dependency: $c" >&2; exit 2; }
done
TMP=$(mktemp -d /tmp/cronowl-trivy.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
IMGS=$(docker ps --format '{{.Image}}' | sort -u)
if [ -z "$IMGS" ]; then
  log "TRIVY_NO_IMAGES"
  exit 0
fi

i=0
for img in $IMGS; do
  i=$((i+1))
  printf '%s\n' "$img" > "$TMP/$i.img"
  if ! timeout -k 5 420 nice -n 19 ionice -c3 "$TRIVY_BIN" image --image-src docker --scanners vuln --severity HIGH,CRITICAL --no-progress --quiet --cache-dir "$CACHE" --format json "$img" > "$TMP/$i.json" 2> "$TMP/$i.err"; then
    : > "$TMP/$i.fail"
  fi
  if [ ! -s "$TMP/$i.json" ]; then : > "$TMP/$i.fail"; fi
done

REPORT_OUT="$REPORT"
[ "${DRY:-0}" = "1" ] && REPORT_OUT="${REPORT}.dry"
OWL_SCRIPT_PATH="$ROOT/checks/trivy-scan.sh"
export OWL_ROLE="$ROLE" OWL_HOST="$HOST" OWL_ACCEPTED="$ACCEPTED_CVES" OWL_CLOSED="$CLOSED_PATTERNS" OWL_REPORT_OUT="$REPORT_OUT" OWL_SCRIPT_PATH OWL_LOG="$LOG"

python3 - "$TMP" "$STATE" <<'PY'
import sys, os, json, time, datetime
from collections import defaultdict

tmp, state_path = sys.argv[1], sys.argv[2]
role = os.environ.get('OWL_ROLE', '')
host = os.environ.get('OWL_HOST', '')
report_out = os.environ['OWL_REPORT_OUT']
accepted_ids = set(x.strip() for x in os.environ.get('OWL_ACCEPTED', '').split(',') if x.strip())
closed_patterns = [x.strip() for x in os.environ.get('OWL_CLOSED', '').split(',') if x.strip()]
now = time.strftime('%Y-%m-%d %H:%M:%S')
today = now[:10]

def repo_of(img):
    name = img.split('/')[-1]
    if ':' in name:
        return img[:img.rfind(':')]
    return img

def short_img(img):
    return img.split('/')[-1]

def is_closed(img):
    return any(p in img for p in closed_patterns)

prev = {}
if os.path.exists(state_path):
    try:
        prev = json.load(open(state_path))
    except Exception:
        prev = {}
prev_vulns = prev.get('vulns') or {}
first_run = not bool(prev_vulns)

records = {}
image_stats = []
failed = []
failed_repos = set()
scanned = 0
raw_c = raw_h = 0

for n in range(1, 1000):
    imgf = os.path.join(tmp, f'{n}.img')
    if not os.path.exists(imgf):
        break
    img = open(imgf).read().strip()
    repo = repo_of(img)
    jf = os.path.join(tmp, f'{n}.json')
    if os.path.exists(os.path.join(tmp, f'{n}.fail')) or not os.path.exists(jf):
        failed.append(img)
        failed_repos.add(repo)
        image_stats.append({'img': img, 'status': 'FAIL'})
        continue
    try:
        d = json.load(open(jf))
    except Exception:
        failed.append(img)
        failed_repos.add(repo)
        image_stats.append({'img': img, 'status': 'FAIL'})
        continue
    scanned += 1
    closed = is_closed(img)
    vulns = []
    for r in d.get('Results') or []:
        for v in r.get('Vulnerabilities') or []:
            vulns.append(v)
    st = {'img': img, 'status': 'OK', 'raw_c': 0, 'raw_h': 0,
          'uniq_c': set(), 'uniq_h': set(), 'act_c': set(), 'act_h': set(),
          'unfix_c': set(), 'unfix_h': set(), 'closed_c': set(), 'closed_h': set(),
          'acc_set': set()}
    for v in vulns:
        vid = v.get('VulnerabilityID') or ''
        if not vid:
            continue
        sev = 'CRITICAL' if v.get('Severity') == 'CRITICAL' else 'HIGH'
        if sev == 'CRITICAL':
            st['raw_c'] += 1
        else:
            st['raw_h'] += 1
        pkg = v.get('PkgName') or ''
        inst = v.get('InstalledVersion') or ''
        fixed = (v.get('FixedVersion') or '').strip()
        title = (v.get('Title') or '').replace('\n', ' ')[:100]
        st['uniq_c' if sev == 'CRITICAL' else 'uniq_h'].add(vid)
        accepted = vid in accepted_ids
        fixable = bool(fixed)
        actionable = fixable and not closed and not accepted
        if closed:
            st['closed_c' if sev == 'CRITICAL' else 'closed_h'].add(vid)
        elif accepted:
            st['acc_set'].add(vid)
        elif fixable:
            st['act_c' if sev == 'CRITICAL' else 'act_h'].add(vid)
        else:
            st['unfix_c' if sev == 'CRITICAL' else 'unfix_h'].add(vid)
        key = f'{repo}|{vid}|{pkg}'
        rec = {
            'key': key, 'img': img, 'repo': repo, 'vid': vid, 'sev': sev,
            'pkg': pkg, 'installed': inst, 'fixed': fixed, 'title': title,
            'fixable': fixable, 'accepted': accepted, 'closed': closed,
            'actionable': actionable,
        }
        old = records.get(key)
        if old:
            # 同一 CVE 同包重复记录：取更严重者，补齐修复信息
            if rec['sev'] == 'CRITICAL':
                old['sev'] = 'CRITICAL'
            if rec['fixed'] and not old['fixed']:
                old['fixed'] = rec['fixed']
            old['actionable'] = old['fixable'] and not old['closed'] and not old['accepted']
        else:
            records[key] = rec
    raw_c += st['raw_c']
    raw_h += st['raw_h']
    image_stats.append(st)

# 保留扫描失败镜像的上周状态，避免下周被误判为“新增”
cur_vulns = {}
for key, rec in records.items():
    old = prev_vulns.get(key) or {}
    cur_vulns[key] = {
        'severity': rec['sev'], 'fixable': rec['fixable'], 'accepted': rec['accepted'],
        'closed': rec['closed'], 'actionable': rec['actionable'],
        'pkg': rec['pkg'], 'installed': rec['installed'], 'fixed': rec['fixed'],
        'first_seen': old.get('first_seen', today), 'last_seen': today,
    }
for key, old in prev_vulns.items():
    repo = key.split('|', 1)[0]
    if repo in failed_repos and key not in cur_vulns:
        carried = dict(old)
        carried['last_seen'] = today
        cur_vulns[key] = carried

prev_actionable = {k: v for k, v in prev_vulns.items() if v.get('actionable')}
new_act_keys = [k for k, v in cur_vulns.items() if v.get('actionable') and not (prev_vulns.get(k) or {}).get('actionable')]
resolved_keys = [k for k in prev_actionable if k not in cur_vulns and k.split('|', 1)[0] not in failed_repos]

# 统计口径：按“镜像+唯一 CVE”去重
def pair_count(keys, severity=None, action_filter=None):
    s = set()
    for k in keys:
        v = cur_vulns.get(k) or {}
        if severity and v.get('severity') != severity:
            continue
        if action_filter is not None and v.get('actionable') is not action_filter:
            continue
        parts = k.split('|')
        s.add((parts[0], parts[1]))
    return len(s)

all_action_keys = [k for k, v in cur_vulns.items() if v.get('actionable')]
act_c = pair_count(all_action_keys, 'CRITICAL')
act_h = pair_count(all_action_keys, 'HIGH')
new_c = pair_count(new_act_keys, 'CRITICAL')
new_h = pair_count(new_act_keys, 'HIGH')
resolved_pairs = set((k.split('|')[0], k.split('|')[1]) for k in resolved_keys)
closed_keys = [k for k, v in cur_vulns.items() if v.get('closed')]
closed_c = pair_count(closed_keys, 'CRITICAL')
closed_h = pair_count(closed_keys, 'HIGH')
unfix_keys = [k for k, v in cur_vulns.items() if (not v.get('closed')) and (not v.get('accepted')) and (not v.get('fixable'))]
unfix_c = pair_count(unfix_keys, 'CRITICAL')
unfix_h = pair_count(unfix_keys, 'HIGH')
new_unfix_keys = [k for k in unfix_keys if k not in prev_vulns]
new_unfix_c = pair_count(new_unfix_keys, 'CRITICAL')
new_unfix_h = pair_count(new_unfix_keys, 'HIGH')
accepted_vids = set()
for k, v in cur_vulns.items():
    if v.get('accepted'):
        accepted_vids.add(k.split('|')[1])
uniq_c = sum(len(s['uniq_c']) for s in image_stats if s['status'] == 'OK')
uniq_h = sum(len(s['uniq_h']) for s in image_stats if s['status'] == 'OK')

def pkg_brief(recs, limit=2):
    groups = defaultdict(list)
    for r in recs:
        groups[(r['pkg'], r['sev'])].append(r)
    items = []
    for (pkg, sev), rs in groups.items():
        vids = sorted(set(x['vid'] for x in rs))
        fixed = sorted(set(x['fixed'] for x in rs if x['fixed']))
        fx = fixed[0] + ('等' if len(fixed) > 1 else '') if fixed else ''
        items.append((0 if sev == 'CRITICAL' else 1, -len(vids), pkg, fx, len(vids)))
    items.sort()
    out = []
    for _, _, pkg, fx, cnt in items[:limit]:
        s = f'{pkg}→{fx}'
        if cnt > 1:
            s += f'({cnt}项)'
        out.append(s)
    s = '、'.join(out)
    if len(items) > limit:
        s += f' 等共{len(items)}个包'
    return s

img_action = defaultdict(list)
for r in records.values():
    if r['actionable']:
        img_action[r['img']].append(r)
img_action_sorted = sorted(
    img_action.items(),
    key=lambda kv: (-len({x['vid'] for x in kv[1] if x['sev'] == 'CRITICAL'}),
                    -len({x['vid'] for x in kv[1] if x['sev'] == 'HIGH'}), kv[0])
)

# ---------- 生成可读报告 ----------
lines = []
lines.append(f'CronOwl 容器镜像漏洞扫描报告（{host} / {role}）')
lines.append(f'扫描时间: {now}')
lines.append(f'扫描镜像数: {scanned}，扫描失败: {len(failed)}')
lines.append('口径: 仅统计 HIGH / CRITICAL；“唯一 CVE”按镜像内去重；“可修复”= Trivy 给出修复版本且不属于闭源/已接受观察项。')
lines.append('')
lines.append('## 一、优先处理（有修复版本的严重漏洞）')
crit_imgs = [(img, [r for r in recs if r['sev'] == 'CRITICAL']) for img, recs in img_action_sorted]
crit_imgs = [(img, recs) for img, recs in crit_imgs if recs]
if crit_imgs:
    for img, recs in crit_imgs:
        ic = len({x['vid'] for x in recs})
        lines.append(f'### {img}（可修复严重唯一 CVE：{ic}）')
        groups = defaultdict(list)
        for r in recs:
            groups[(r['pkg'], r['installed'], r['fixed'])].append(r['vid'])
        for (pkg, inst, fixed), vids in sorted(groups.items(), key=lambda kv: kv[0][0]):
            uv = sorted(set(vids))
            lines.append(f'- {pkg} {inst} → {fixed}：{"、".join(uv[:10])}')
else:
    lines.append('- 本次没有“有修复版本”的严重漏洞。')
lines.append('')
lines.append('## 二、可修复高危（按镜像汇总，明细见附录）')
high_imgs = []
for img, recs in img_action_sorted:
    hr = [r for r in recs if r['sev'] == 'HIGH']
    if hr:
        high_imgs.append((img, hr))
if high_imgs:
    for img, recs in high_imgs:
        ih = len({x['vid'] for x in recs})
        lines.append(f'- {img}：可修复高危唯一 CVE {ih}；先看：{pkg_brief(recs, 3)}')
    lines.append('- 建议：能重建/升级镜像的，先内网验证再切流量；基础包漏洞通常随镜像重建一起消除，不必逐包手工处理。')
else:
    lines.append('- 无。')
lines.append('')
lines.append('## 三、暂无修复版本（观察，不单独告警）')
if unfix_keys:
    for img in sorted(set(r['img'] for r in records.values() if not r['fixable'] and not r['closed'] and not r['accepted'])):
        recs = [r for r in records.values() if r['img'] == img and not r['fixable'] and not r['closed'] and not r['accepted']]
        ic = len({r['vid'] for r in recs if r['sev'] == 'CRITICAL'})
        ih = len({r['vid'] for r in recs if r['sev'] == 'HIGH'})
        pkgs = sorted(set(r['pkg'] for r in recs))
        lines.append(f'- {img}：唯一 CVE 严重 {ic} / 高危 {ih}；涉及包 {", ".join(pkgs[:8])}{" 等" if len(pkgs) > 8 else ""}')
else:
    lines.append('- 无（本次没有无补丁的第三方镜像漏洞）。')
lines.append('')
lines.append('## 四、闭源镜像 / 已接受观察（不周周催）')
if closed_keys:
    for img in sorted(set(r['img'] for r in records.values() if r['closed'])):
        recs = [r for r in records.values() if r['img'] == img and r['closed']]
        ic = len({r['vid'] for r in recs if r['sev'] == 'CRITICAL'})
        ih = len({r['vid'] for r in recs if r['sev'] == 'HIGH'})
        lines.append(f'- {img}：唯一 CVE 严重 {ic} / 高危 {ih}；闭源镜像，跟随官方镜像更新，由镜像 digest 巡检负责提醒。')
if accepted_vids:
    lines.append(f'- 已接受观察：{", ".join(sorted(accepted_vids))}（busybox 基础包，非 HTTP 处理链路）。')
if not closed_keys and not accepted_vids:
    lines.append('- 无。')
lines.append('')
lines.append('## 五、逐镜像统计')
lines.append('| 镜像 | 状态 | 原始行 严/高 | 唯一 CVE 严/高 | 可修复 严/高 | 无补丁 严/高 | 闭源 严/高 |')
lines.append('|---|---|---:|---:|---:|---:|---:|')
for s in image_stats:
    if s['status'] != 'OK':
        lines.append(f"| {s['img']} | FAIL | - | - | - | - | - |")
        continue
    lines.append(f"| {s['img']} | OK | {s['raw_c']}/{s['raw_h']} | {len(s['uniq_c'])}/{len(s['uniq_h'])} | {len(s['act_c'])}/{len(s['act_h'])} | {len(s['unfix_c'])}/{len(s['unfix_h'])} | {len(s['closed_c'])}/{len(s['closed_h'])} |")
lines.append('')
lines.append('## 六、与上次对比')
if first_run:
    lines.append('- 首次建立基线（本周没有上周数据可对比）。')
else:
    lines.append(f'- 新增可修复：严重 {new_c} / 高危 {new_h}；本周已消除：{len(resolved_pairs)} 项唯一 CVE。')
    lines.append(f'- 新增暂无补丁：严重 {new_unfix_c} / 高危 {new_unfix_h}（仅记录，不催办）。')
if failed:
    lines.append('')
    lines.append('## 七、扫描失败的镜像')
    for x in failed:
        lines.append(f'- {x}')
lines.append('')
lines.append('## 附录：可修复高危包级明细')
if high_imgs:
    for img, recs in high_imgs:
        lines.append(f'### {img}')
        groups = defaultdict(list)
        for r in recs:
            groups[(r['pkg'], r['installed'], r['fixed'])].append(r['vid'])
        for (pkg, inst, fixed), vids in sorted(groups.items(), key=lambda kv: kv[0][0]):
            uv = sorted(set(vids))
            shown = '、'.join(uv[:8]) + (f' 等 {len(uv)} 项' if len(uv) > 8 else '')
            lines.append(f'- {pkg} {inst} → {fixed}：{shown}')
else:
    lines.append('- 无。')
if not records:
    lines.append('')
    lines.append('本次未发现 HIGH/CRITICAL 漏洞。')
with open(report_out, 'w') as f:
    f.write('\n'.join(lines) + '\n')

# ---------- 判断是否告警 ----------
def unique_ids(keys, severity):
    s = set()
    for k in keys:
        v = cur_vulns.get(k) or {}
        if v.get('severity') == severity:
            s.add((k.split('|')[0], k.split('|')[1]))
    return s

new_act_key_set = set(new_act_keys)
new_c_ids = unique_ids(new_act_key_set, 'CRITICAL')
new_h_ids = unique_ids(new_act_key_set, 'HIGH')
has_new_action = bool(new_c_ids or new_h_ids)
has_action = bool(act_c or act_h)
ok_n = scanned
fail_n = len(failed)

last_alert = prev.get('last_alert') or ''
days_since_alert = 999
if last_alert:
    try:
        dt = datetime.datetime.strptime(last_alert, '%Y-%m-%d %H:%M:%S')
        days_since_alert = (datetime.datetime.now() - dt).days
    except Exception:
        days_since_alert = 999

need_alert = 0
mode = 'no_alert'
msg = ''

def action_lines(limit_images=4):
    out = []
    for idx, (img, recs) in enumerate(img_action_sorted[:limit_images], 1):
        ic = len({x['vid'] for x in recs if x['sev'] == 'CRITICAL'})
        ih = len({x['vid'] for x in recs if x['sev'] == 'HIGH'})
        out.append(f'{idx}. {short_img(img)}：可修复严重 {ic} / 高危 {ih}；重点包：{pkg_brief(recs)}')
    if len(img_action_sorted) > limit_images:
        out.append(f'   …另有 {len(img_action_sorted) - limit_images} 个镜像有可修复项，见完整报告')
    return out

def non_action_line():
    parts = []
    if unfix_c or unfix_h:
        parts.append(f'暂无补丁 严重 {unfix_c} / 高危 {unfix_h}（仅观察）')
    if closed_c or closed_h:
        parts.append(f'闭源镜像 严重 {closed_c} / 高危 {closed_h}（跟随官方镜像更新）')
    if accepted_vids:
        parts.append(f'已接受观察 {len(accepted_vids)} 个 CVE')
    return '；'.join(parts)

fail_names = '、'.join(short_img(x) for x in failed[:5]) + (' 等' if len(failed) > 5 else '')

if ok_n == 0:
    need_alert = 1; mode = 'all_failed'
    msg = (
        f'【CronOwl 告警】每周镜像漏洞体检没跑成（Trivy）\n'
        f'- 哪里：{host}（{role}）\n- 什么时候：{now}\n'
        f'- 发生了什么：{fail_n} 个在跑镜像全部扫描失败，多半是漏洞库下载或本地磁盘/进程异常。\n'
        f'- 怎么办：登录主机执行 {os.environ.get("OWL_SCRIPT_PATH", "checks/trivy-scan.sh")} 看报错；日志在 {os.environ.get("OWL_LOG", "/var/log/cronowl.log")}。'
    )
elif first_run and has_action:
    need_alert = 1; mode = 'baseline'
    msg = (
        f'【CronOwl 告警】容器镜像周检：首次按新口径建立基线\n'
        f'- 哪里：{host}（{role}）\n- 什么时候：{now}\n'
        f'- 当前待处理可修复：严重 {act_c} / 高危 {act_h}（有修复版本；按镜像去重唯一 CVE）\n'
        f'- 先处理（优先严重）：\n' + '\n'.join('  ' + x for x in action_lines()) + '\n'
        f'- 无需单独处理：{non_action_line() or "无"}\n'
        f'- 完整报告：{report_out.replace(".dry", "")}\n'
        f'- 说明：以后仅“新增可修复/扫描失败/月度待办”提醒，相同问题约 28 天内不重复催。'
    )
    if fail_n:
        msg += f'\n- 另有 {fail_n} 个镜像没扫成：{fail_names}'
elif has_new_action:
    need_alert = 1; mode = 'new'
    msg = (
        f'【CronOwl 告警】容器镜像周检：发现新增可修复漏洞\n'
        f'- 哪里：{host}（{role}）\n- 什么时候：{now}\n'
        f'- 本周新增可修复：严重 {len(new_c_ids)} / 高危 {len(new_h_ids)}（按镜像去重唯一 CVE）\n'
        f'- 当前待处理可修复：严重 {act_c} / 高危 {act_h}；本周已消除 {len(resolved_pairs)} 项\n'
        f'- 先处理（有修复版本，优先严重）：\n' + '\n'.join('  ' + x for x in action_lines()) + '\n'
        f'- 无需单独处理：{non_action_line() or "无"}\n'
        f'- 完整报告：{report_out.replace(".dry", "")}\n'
        f'- 说明：相同问题约 28 天内不重复催；先内网验证再切流量，不自动改配置。'
    )
    if fail_n:
        msg += f'\n- 另有 {fail_n} 个镜像没扫成：{fail_names}'
elif fail_n:
    need_alert = 1; mode = 'partial_failed'
    msg = (
        f'【CronOwl 告警】每周镜像漏洞体检有镜像没扫成（Trivy）\n'
        f'- 哪里：{host}（{role}）\n- 什么时候：{now}\n'
        f'- 结果：成功 {ok_n} 个、失败 {fail_n} 个（{fail_names}）；当前可修复待处理 严重 {act_c} / 高危 {act_h}\n'
        f'- 完整报告：{report_out.replace(".dry", "")}\n- 怎么办：看报告末尾失败镜像；下周日会自动重试。'
    )
elif has_action and days_since_alert >= 28:
    need_alert = 1; mode = 'monthly'
    msg = (
        f'【CronOwl 告警】容器镜像周检：月度待办提醒（本周无新增）\n'
        f'- 哪里：{host}（{role}）\n- 什么时候：{now}\n'
        f'- 当前待处理可修复：严重 {act_c} / 高危 {act_h}（按镜像去重唯一 CVE）\n'
        f'- 先处理（优先严重）：\n' + '\n'.join('  ' + x for x in action_lines()) + '\n'
        f'- 无需单独处理：{non_action_line() or "无"}\n'
        f'- 完整报告：{report_out.replace(".dry", "")}\n'
        f'- 说明：上次告警在 {last_alert or "从未"}；无新增时约 28 天汇总提醒一次。'
    )
else:
    need_alert = 0; mode = 'baseline_none' if first_run else ('no_new_actionable' if has_action else 'no_actionable')

with open(os.path.join(tmp, 'alert.txt'), 'w') as f:
    f.write(msg)
with open(os.path.join(tmp, 'need_alert'), 'w') as f:
    f.write('1' if need_alert else '0')
with open(os.path.join(tmp, 'alert_mode'), 'w') as f:
    f.write(mode)
stats = (f'ok={ok_n} fail={fail_n} raw_c={raw_c} raw_h={raw_h} unique_c={uniq_c} unique_h={uniq_h} '
         f'action_c={act_c} action_h={act_h} new_action_c={len(new_c_ids)} new_action_h={len(new_h_ids)} '
         f'unfixed_c={unfix_c} unfixed_h={unfix_h} closed_c={closed_c} closed_h={closed_h} '
         f'accepted={len(accepted_vids)} mode={mode}')
with open(os.path.join(tmp, 'stats'), 'w') as f:
    f.write(stats)

new_state = {'updated': now, 'last_scan': now, 'last_alert': last_alert, 'vulns': cur_vulns}
with open(os.path.join(tmp, 'state.new'), 'w') as f:
    json.dump(new_state, f, ensure_ascii=False, indent=1)
PY

STATS=$(cat "$TMP/stats" 2>/dev/null || echo 'stats_missing')
MODE=$(cat "$TMP/alert_mode" 2>/dev/null || echo 'error')
NEED=$(cat "$TMP/need_alert" 2>/dev/null || echo '0')
MSG=$(cat "$TMP/alert.txt" 2>/dev/null || true)
TIMESTAMP=$(date '+%F %T')
log "TRIVY_SCAN $STATS"

# 正式运行无论是否告警都要更新报告与归档
if [ "${DRY:-0}" != "1" ] && [ "$REPORT_OUT" != "$REPORT" ] && [ -f "$REPORT_OUT" ]; then
  [ -f "$REPORT" ] && cp -f "$REPORT" "$REPORT.prev" 2>/dev/null || true
  mv -f "$REPORT_OUT" "$REPORT"
  cp -f "$REPORT" "$ARCHIVE_DIR/trivy-report-$(date +%Y%m%d).txt" 2>/dev/null || true
fi

if [ "$NEED" != "1" ]; then
  [ "${DRY:-0}" = "1" ] && { echo "NO_ALERT mode=$MODE $STATS"; exit 0; }
  [ -f "$TMP/state.new" ] && mv -f "$TMP/state.new" "$STATE"
  log "TRIVY_NO_ALERT mode=$MODE"
  exit 0
fi

if [ "${DRY:-0}" = "1" ]; then
  printf '%s\n' "$MSG"
  exit 0
fi

if [ "${TEST_MODE:-0}" = "1" ]; then
  (
    # shellcheck source=/dev/null
    . "$ALERT"
    send_alert "$MSG"
  )
  rc=$?
  if [ "$rc" -eq 0 ]; then log "TRIVY_TEST_ALERT_OK mode=$MODE"; else log "TRIVY_TEST_ALERT_FAIL rc=$rc mode=$MODE"; fi
  exit 0
fi

# 仅正式运行才发送告警并推进状态
(
  # shellcheck source=/dev/null
  . "$ALERT"
  send_alert "$MSG"
)
rc=$?
if [ "$rc" -eq 0 ]; then
  python3 - "$TMP/state.new" "$TIMESTAMP" <<'PY'
import json, sys
p, ts = sys.argv[1], sys.argv[2]
try:
    d = json.load(open(p))
except Exception:
    sys.exit(0)
d['last_alert'] = ts
json.dump(d, open(p, 'w'), ensure_ascii=False, indent=1)
PY
  mv -f "$TMP/state.new" "$STATE"
  log "TRIVY_ALERT_SENT mode=$MODE"
else
  log "TRIVY_ALERT_FAIL rc=$rc mode=$MODE"
fi
exit 0