# Changelog

All notable changes of this repo. Versions follow SemVer with a `v` tag.

## [0.1.0] Uptime Garden, monitoring stack base

### Added

- Compose project `monitoring` with Prometheus v3.13.5, Alertmanager v0.33.1, Grafana 13.1.0 and node-exporter v1.11.1, pinned image tags, three named volumes.
- Prometheus config with four scrape jobs (prometheus, alertmanager, grafana, node) and Alertmanager as alert target.
- Alertmanager config with grouping and the `null` receiver only; the Slack route follows in a later release.
- Grafana data source for Prometheus, provisioned from a file.
- `monitoring/.env.example` for the Grafana admin password; `.env` is ignored by Git.
- `tests/check-monitoring-stack.sh`: repeats the config checks, target health and Grafana data source health.
- Docs: architecture overview, network plan, troubleshooting, evidence for Docker and the monitoring stack.
- Repo hygiene files: `.gitignore`, `.gitattributes`, `.editorconfig`.
