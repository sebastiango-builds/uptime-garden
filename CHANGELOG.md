# Changelog

All notable changes of this repo. Versions follow SemVer with a `v` tag.

## [0.4.0] Uptime Garden: observability part 3

### Added

- `monitoring/prometheus/rules/slo-shop-api.yml`: SLO for `shop-api` (99.5 % of the requests without a 5xx over 30 days) with 6 recording rules for the 5xx ratio and 3 multi-window burn-rate alerts (fast 14.4x, medium 6x, slow 3x).
- Compose secret `slack_webhook_url` for Alertmanager; the file lives only on the host in `monitoring/secrets/`, which is ignored by Git.
- Evidence for the SLO alerts and the Slack notification from a live demo with an error burst, with three screenshots in `docs/images/`.
- Troubleshooting: ticket alert without a Slack message, Slack counter at 0 right after a test alert.

### Changed

- `monitoring/alertmanager/alertmanager.yml`: SLO alerts go to Slack, every other alert to the `null` receiver; a `page` alert holds back the `ticket` alert of the same SLO. The file is now the one from the host.
- `monitoring/prometheus/prometheus.yml`: comment about the rules folder corrected.
- `tests/check-monitoring-stack.sh`: also checks the rule file, the 9 loaded rules, the route to Slack and the secret inside the container (20 checks).
- Docs: README, architecture overview, network plan and the monitoring-stack evidence describe the alert path; kernel version updated.
- `.gitattributes`: PNG files are binary.

## [0.3.0] Uptime Garden: observability part 2

### Added

- `monitoring/grafana/provisioning/dashboards/dashboards.yml`: dashboard provider `shop-dashboards` (type file, folder `Shop`, deletion and UI edits disabled, folder re-read every 30 s).
- `monitoring/grafana/provisioning/dashboards/shop-red.json`: Grafana dashboard `shop-api RED` (uid `shop-red`) with 10 panels for rate, errors and duration of `shop-api`, provisioned from the file at startup.
- Evidence for the dashboard: provisioning log, Grafana API answers and panel queries with data.
- Troubleshooting: Compose outside the project folder, the 401 answer of the Grafana API.

### Changed

- `tests/check-monitoring-stack.sh`: checks the dashboard `shop-red` through the Grafana API (provisioned, folder `Shop`, 10 panels).
- Docs: README and architecture overview describe the dashboard provisioning.

## [0.2.0] Uptime Garden: observability part 1

### Added

- `monitoring/app/`: demo service `shop-api` (FastAPI, Python 3.13 slim image, pinned fastapi, uvicorn and prometheus-client, unprivileged user, one uvicorn process) with a product list, single products and orders; a configurable share of orders fails with 500 and a share of requests is slow.
- RED metrics in `shop-api`: counter `http_requests_total` by method, route template and status, histogram `http_request_duration_seconds` by method and route, served on `/metrics`.
- Load generator `loadgen` (3 workers, about 8 requests per second) from the same build context.
- Services `shop-api` (image `shop-api:1.1.0`, port 8000) and `loadgen` (image `shop-loadgen:1.1.0`) in the Compose project `monitoring`, now six containers.
- Prometheus scrape job `shop-api` (fifth job).
- Evidence for `shop-api` and the RED metrics.

### Changed

- `tests/check-monitoring-stack.sh`: checks six containers, five targets including `shop-api`, and the `shop-api` health and `/metrics` counter.
- Config comments: course references and the chat notification mention removed.
- Docs: README, architecture overview, network plan (port 8000, SSH tunnel to the Prometheus UI) and troubleshooting updated for the new services.
- `.gitignore`: Python cache files.
- Docs of v0.1.0: the check script ran on the host and passed, the web UIs were opened through SSH port forwarding, the lab addresses are meant to be reachable only through VPN and SSH.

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
