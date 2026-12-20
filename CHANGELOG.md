# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project adheres to [Semantic Versioning](https://semver.org/).

## [0.3.0] - 2026-12-20

### Added

- `checks/waf-attack.sh`: read-only SafeLine (雷池) WAF attack log monitor. Queries SafeLine PostgreSQL via `docker exec psql`, records a first-run baseline, batches new attacks into one plain-language alert per `WAF_MIN_INTERVAL`, and distinguishes all blocked / partially unblocked / none blocked with different next steps.
- WAF attack monitor guardrails: offset advances only after a successful alert send; quiet-window attacks accumulate without moving the offset; database read failures send a cooldown-limited alert; `DRY=1` + `WAF_FROM_ID` allow safe previews without state changes.
- WAF configuration options: `WAF_DOCKER`, `WAF_PG_CONTAINER`, `WAF_PG_USER`, `WAF_PG_DB`, `WAF_MIN_INTERVAL`, `WAF_VOLUME_REMIND`, `WAF_FAIL_COOLDOWN`.
- `tests/waf-attack-smoke.sh`: offline smoke test covering baseline, batching, all-blocked, partial-unblocked, none-blocked preview, and database read failure paths.
- README sections for WAF attack triage, real alert examples, configuration, cron entry, and safety boundaries; architecture and alert catalog updated.

## [0.2.1] - 2026-12-20

### Fixed

- Daily digest now shows the optional Agent patrol line only when `OWL_AGENT_CMD` is configured or `agent_patrol.json` exists, avoiding a misleading `未运行` line for users who keep Agent patrol disabled.
- Agent patrol Docker snapshot now checks `restarting` and `unhealthy` containers with separate queries instead of combining both filters with AND.

## [0.2.0] - 2026-12-20

### Added

- Optional Agent background patrol (`agent/patrol.sh` + `agent/patrol-prompt.md`): cron wakes an external Agent CLI on a schedule, feeds it a bounded system/monitoring snapshot over stdin, and sends only actionable plain-language findings through `lib/alert.sh`.
- Agent patrol guardrails: `SILENT`/`NO_ACTION` stays quiet, actionable message hash + cooldown dedupe, execution failure alerting, bounded context size, redacted log excerpts, and `DRY=1` preview mode.
- Agent patrol state (`agent_patrol.json`) and daily digest integration.
- `OWL_AGENT_CMD`, `OWL_AGENT_TIMEOUT`, `OWL_AGENT_COOLDOWN`, `OWL_AGENT_MAX_CONTEXT` configuration options and installer support for `agent/`.
- `tests/agent-patrol-smoke.sh` offline test coverage for silent, actionable, duplicate-suppressed, failure, and dry-run paths.

### Changed

- README now leads with real plain-language alert examples and documents the optional v0.2 Agent patrol workflow and safety boundaries.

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