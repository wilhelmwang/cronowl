# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project adheres to [Semantic Versioning](https://semver.org/).

## [0.1.0] - 2026-12-20

### Added

- Initial public, sanitized release extracted from a real two-host production monitoring setup.
- Core library: configuration loader, JSON state writer, cooldown helpers.
- Unified alert egress: WeCom app, WeCom group bot, Feishu, DingTalk and generic webhook; dry-run mode by default when unconfigured.
- `lib/run-and-alert.sh`: cron task failure wrapper with 30-minute per-task suppression.
- `checks/http-probe.sh`: multi-target HTTP status and latency check with recovery notification.
- `checks/cert-check.sh`: TLS handshake and certificate expiry check.
- `checks/backup-freshness.sh`: backup age and gzip integrity check.
- `checks/peer-watch.sh`: reverse peer probe with consecutive-failure threshold and re-notify window.
- `checks/trivy-scan.sh`: weekly container image scan with unique-CVE dedupe, fixable/unfixed/closed/accepted split, new-only alerting and 28-day reminder policy.
- `digest/daily.sh`: compact daily digest from local state files.
- Safe installer (dry-run by default; never edits crontab automatically).
- Static demo page with synthetic data.
- Documentation: architecture, alert catalog, runbook, open-source release checklist, security policy, contributing guide.
- CI workflow: syntax check, ShellCheck, smoke tests and gitleaks.

### Known limitations

- v0.1 focuses on core checks; SSH, AIDE, WAF, cloud alarm callback and image digest adapters are planned for later releases.
- No web UI or persistent metrics database by design.