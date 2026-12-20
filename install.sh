#!/usr/bin/env bash
# install.sh — safe installer. Dry-run by default; never edits crontab automatically.
# Usage:
#   ./install.sh                    # print planned actions
#   sudo ./install.sh --apply       # copy files to /opt/cronowl
#   sudo ./install.sh --apply --prefix /opt/cronowl

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APPLY=0
PREFIX=/opt/cronowl
while [ "$#" -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1 ;;
    --dry-run) APPLY=0 ;;
    --prefix) shift; PREFIX="${1:?missing prefix}" ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
  shift
done

echo "CronOwl install plan"
echo "  source : $ROOT"
echo "  target : $PREFIX"
echo "  config : /etc/cronowl/cronowl.env"
echo "  state  : /var/lib/cronowl"
if [ "$APPLY" != "1" ]; then
  echo "DRY-RUN: would copy lib/, checks/, digest/, agent/ to $PREFIX"
  echo "DRY-RUN: would create /etc/cronowl and copy example configs if absent"
  echo "Re-run with --apply as root to install; cron entries are printed, never edited automatically."
  exit 0
fi
[ "$(id -u)" -eq 0 ] || { echo "run as root with --apply" >&2; exit 1; }

mkdir -p "$PREFIX" /etc/cronowl /var/lib/cronowl
cp -a "$ROOT/lib" "$ROOT/checks" "$ROOT/digest" "$ROOT/agent" "$PREFIX/"
chmod 755 "$PREFIX/lib"/*.sh "$PREFIX/checks"/*.sh "$PREFIX/digest"/*.sh "$PREFIX/agent"/*.sh
[ -f /etc/cronowl/cronowl.env ] || cp "$ROOT/config/cronowl.env.example" /etc/cronowl/cronowl.env
[ -f /etc/cronowl/site.conf ] || cp "$ROOT/config/site.example.conf" /etc/cronowl/site.conf
chmod 600 /etc/cronowl/cronowl.env /etc/cronowl/site.conf
echo "Installed to $PREFIX"
echo "Next: edit /etc/cronowl/cronowl.env and /etc/cronowl/site.conf"
echo "Example cron:"
echo "  */5 * * * * bash $PREFIX/checks/http-probe.sh >/dev/null 2>&1"
echo "  10 8 * * *   bash $PREFIX/checks/cert-check.sh >/dev/null 2>&1"
echo "  */10 * * * * bash $PREFIX/checks/backup-freshness.sh >/dev/null 2>&1"
echo "  */2 * * * *  bash $PREFIX/checks/peer-watch.sh >/dev/null 2>&1"
echo "  0 9,21 * * * bash $PREFIX/digest/daily.sh --send >/dev/null 2>&1"
echo "  # optional Agent background patrol (set OWL_AGENT_CMD first):"
echo "  # */30 * * * * bash $PREFIX/agent/patrol.sh >/dev/null 2>&1"
echo "  # optional SafeLine WAF attack monitor (SafeLine host only, read-only):"
echo "  # */5 * * * * bash $PREFIX/checks/waf-attack.sh >/dev/null 2>&1"