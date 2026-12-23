# Evidence: grafana-dashboard

This page shows that Grafana provisions the dashboard `shop-api RED` from the files in `monitoring/grafana/provisioning/dashboards/`, that the Grafana API returns it and that its panel queries return data.

## Claims covered

| # | claim |
|---|---|
| 1 | Grafana provisions the dashboards from the files at startup |
| 2 | The Grafana search API returns the dashboard `shop-red` (title `shop-api RED`, tags `red` and `shop-api`) in the folder `Shop` |
| 3 | Grafana serves the dashboard as a provisioned file dashboard with 10 panels, not as one built in the UI |
| 4 | The RED panels have data: the queries for request rate, 5xx error ratio and p95 latency return values |

## Setup

- Host: `uptimegarden-n`, project folder `~/monitoring` of user `creator`.
- Test dates: 2026-12-16 12:19 UTC (restart and API search during the build) and 2026-12-16 14:30 UTC (a later read-only check).
- How it was run: part 1 is an excerpt of the terminal log of the build (`docker compose restart grafana` from `~/monitoring`, `docker logs grafana`, a call of the search API). Part 2 is a read-only check script, run once on the host: HTTP GET calls to Grafana (`localhost:3000`) and Prometheus (`localhost:9090`) only.
- Rights: user `creator` through the `docker` group, no `sudo`. The API calls use the Grafana admin password from the local `.env`; it does not appear in the output.

## Result summary

PASS: the provisioning log, the API answers and all four checks of the later check (`RESULT: PASS`) show every claim above.

## Explanation of the output

Output file: [outputs/grafana-dashboard-output.txt](outputs/grafana-dashboard-output.txt). Part 1 is the build (lines starting with `### build`), part 2 starts at the line `=== evidence grafana-dashboard ...`.

### Part 1: the build

1. After `docker compose restart grafana` from `~/monitoring`, the Grafana log has `starting to provision dashboards` (12:19:00.92) and `finished to provision dashboards` (12:19:01.07) from the logger `provisioning.dashboard`. Grafana read the provider folder at startup. Proves claim 1.
2. The search API (`/api/search?type=dash-db`) returns one dashboard: `"uid": "shop-red"`, `"title": "shop-api RED"`, tags `red` and `shop-api`, `"folderTitle": "Shop"`. These are the uid, title, tags and folder set in [shop-red.json](../../monitoring/grafana/provisioning/dashboards/shop-red.json) and [dashboards.yml](../../monitoring/grafana/provisioning/dashboards/dashboards.yml). The description line is masked in the output: the host file still had a longer description than the repo copy. Proves claim 2.

### Part 2: the later check

1. `/api/dashboards/uid/shop-red` returns `"uid":"shop-red"`, `"title":"shop-api RED"`, `"folderTitle":"Shop"`, `"provisioned":true` and 10 panels (stat and time series), the number of panels in `shop-red.json`. `RESULT: PASS`. The flag `provisioned` shows that Grafana manages the dashboard from the provider, not as a UI dashboard. Proves claim 3.
2. Three panel queries against the Prometheus API, one per RED part, each with `"status":"success"` and a value: request rate about 7.94 requests per second, 5xx error ratio about 0.0049, p95 latency about 0.33 s. `RESULT: PASS` for each. Proves claim 4.

## Limitations

- Claim 4 is shown for 3 of the 10 panels (request rate, 5xx error ratio, p95 latency). The other panels use the same two metrics and functions, but their queries were not run one by one, and the dashboard was not looked at in the browser for this page.
- The check replaces Grafana's `$__rate_interval` with a fixed `[5m]` window; the values are a snapshot of the load generator, no performance baseline.
- The output shows that the dashboard is provisioned and that uid, title, tags and folder match the repo files. It does not compare the whole JSON on the host with the repo copy; the repo copy has a shorter description text.
- The same API check is part of `tests/check-monitoring-stack.sh`; the script was run on the host on 2026-12-16 and passed (16 of 16 checks). Its output is not part of this page.
- The provider settings `disableDeletion` and `allowUiUpdates: false` are configured, but deleting or saving the dashboard in the UI was not tried.
- All checks run on the host itself (`localhost`).
