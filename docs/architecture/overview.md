# Architecture overview

Uptime Garden is a lab for observability. The first release built the base of a monitoring stack on one VM, the second added the thing to monitor: a small demo service with RED metrics and a load generator. This release adds the first Grafana dashboard, provisioned from files in Git instead of clicks. The whole lab is still one `compose.yaml` kept as code.

## Host

- One Debian 13 (trixie) VM `uptimegarden-n`, KVM guest, kernel 6.12.121+deb13-cloud-amd64.
- Two NICs in two lab networks (eth0 10.31.0.7/24, eth1 10.71.1.7/24). Details: [network plan](../network/network-plan.md).
- Docker CE 29.10.2 with the Compose plugin v5.8.1 (containerd v2.4.3, buildx v0.39.1), installed from the official Docker apt repository with a signed keyring. The work user `creator` is in the `docker` group. Evidence: [evidence-docker.md](../evidence/evidence-docker.md).

## Compose project

The whole lab lives in one project folder (`~/monitoring` on the host, [monitoring/](../../monitoring/) in this repo) with a fixed layout:

| path | content | mounted as |
|---|---|---|
| `compose.yaml` | the six services, project name `monitoring` | - |
| `app/` | `main.py` (shop-api), `loadgen.py`, `requirements.txt`, `Dockerfile` | build context of `shop-api` and `loadgen` |
| `prometheus/prometheus.yml` | scrape and alerting config | `/etc/prometheus` read-only |
| `alertmanager/alertmanager.yml` | routing and receivers | `/etc/alertmanager` read-only |
| `grafana/provisioning/datasources/prometheus.yml` | Prometheus data source | `/etc/grafana/provisioning` read-only |
| `grafana/provisioning/dashboards/` | dashboard provider `dashboards.yml` and the RED dashboard `shop-red.json` | `/etc/grafana/provisioning` read-only (same mount) |
| `.env` (local only, not in Git) | Grafana admin password, optional `SHOP_ERROR_RATE` | read by Compose |

## Containers

| service | image | published port | data |
|---|---|---|---|
| prometheus | `prom/prometheus:v3.13.5` | 9090 | volume `prometheus-data`, retention 15 days |
| alertmanager | `prom/alertmanager:v0.33.1` | 9093 | volume `alertmanager-data` |
| grafana | `grafana/grafana:13.1.0` | 3000 | volume `grafana-data` |
| node-exporter | `prom/node-exporter:v1.11.1` | none (9100 inside the Compose network) | reads `/proc`, `/sys` and `/` of the host read-only, `pid: host` |
| shop-api | `shop-api:1.1.0`, built from `app/` | 8000 | none |
| loadgen | `shop-loadgen:1.1.0`, built from `app/` | none | none |

All six use `restart: unless-stopped`. Grafana starts after Prometheus, `loadgen` after `shop-api` (`depends_on`, start order only, no readiness check). The containers use the default network of the Compose project; `compose.yaml` defines no own network. Evidence: [evidence-monitoring-stack.md](../evidence/evidence-monitoring-stack.md), [evidence-shop-api.md](../evidence/evidence-shop-api.md).

## The demo service shop-api

- Built from `app/Dockerfile` on `python:3.13-slim` with pinned fastapi 0.136.1, uvicorn 0.47.0 and prometheus-client 0.25.0. The dependencies are installed in their own layer, so a change of `main.py` does not reinstall them. The app runs as the unprivileged user `appuser` (uid 10001) in one uvicorn process on port 8000; one process because the default registry of prometheus-client counts per process.
- Endpoints: `/` (service status), `GET /api/products` (20 products), `GET /api/products/{product_id}` (404 outside the IDs 1 to 20), `POST /api/orders` (201), `/healthz`, `/metrics`.
- Simulated behaviour, set by environment variables in `compose.yaml`: `ERROR_RATE` is the share of orders that fail with 500 (default 0.02, can be set with `SHOP_ERROR_RATE` in `.env`), `SLOW_RATE` the share of requests that take 0.3 to 1.2 seconds (0.05). The other requests sleep a few milliseconds.
- RED metrics, recorded in one middleware:
  - counter `http_requests_total` with the labels `method`, `route`, `status` (rate and errors),
  - histogram `http_request_duration_seconds` with the labels `method`, `route` and buckets from 5 ms to 5 s (duration).
- The `route` label is the route template (for example `/api/products/{product_id}`), not the raw path, so every product ID does not create a new time series. `/metrics` and `/healthz` are not counted.

## The load generator loadgen

- Runs `loadgen.py` from the same image contents as `shop-api`, as its own container.
- 3 worker threads, each sends one request and waits 0.3 seconds: about 8 requests per second in total. Mix: half product list, 30 percent single products (IDs 1 to 22, so some return 404), 20 percent orders.
- It reaches `shop-api` by service name (`http://shop-api:8000`). It logs only failed requests and waits one second after a connection error.

## Data flow

```mermaid
flowchart LR
  L[loadgen] -- about 8 requests/s --> S[shop-api]
  P[Prometheus] -- scrape every 15s --> S
  P -- scrape --> P
  P -- scrape --> A[Alertmanager]
  P -- scrape --> G[Grafana]
  P -- scrape --> N[node-exporter]
  P -- alerts --> A
  A -- all alerts --> X["receiver null (dropped)"]
  G -- data source, proxy access --> P
  F[dashboard files] -- provisioned at startup, re-read every 30s --> G
```

- Prometheus scrapes five pools every 15 seconds: `prometheus` (itself), `alertmanager`, `grafana`, `node` and `shop-api`. After the new job was added, all five reported `up` with no error.
- The RED view comes from two queries: `sum by (status) (rate(http_requests_total[1m]))` for the rate by status, and `histogram_quantile(0.95, sum by (le, route) (rate(http_request_duration_seconds_bucket[5m])))` for the p95 latency per route. Evidence: [evidence-red-metrics.md](../evidence/evidence-red-metrics.md).
- Prometheus sends alerts to `alertmanager:9093` and loads rule files from `/etc/prometheus/rules/*.yml`. The folder does not exist yet, so no alert rule exists.
- Grafana gets its data source from the provisioning file: name `Prometheus`, uid `prometheus`, `access: proxy` (the Grafana server queries Prometheus), default data source, not editable in the UI, `timeInterval` 15s like the scrape interval. The RED dashboard is provisioned from files too (next section).
- Grafana: admin user `admin`, password from `.env`, sign-up disabled.

## Grafana dashboard provisioning

- The provider [dashboards.yml](../../monitoring/grafana/provisioning/dashboards/dashboards.yml) defines one provider `shop-dashboards` of type `file`: Grafana loads every dashboard JSON in `/etc/grafana/provisioning/dashboards` into the folder `Shop` and re-reads the folder every 30 seconds. `disableDeletion: true` and `allowUiUpdates: false` keep the file as the only source: the dashboard cannot be deleted or saved in the UI.
- No change to `compose.yaml` was needed: the whole `grafana/provisioning` folder is mounted read-only into Grafana since the first release.
- The dashboard [shop-red.json](../../monitoring/grafana/provisioning/dashboards/shop-red.json): uid `shop-red`, title `shop-api RED`, tags `red` and `shop-api`, refresh 30 s, time range the last hour, data source uid `prometheus` (the provisioned data source).
- 10 panels on the `shop-api` metrics of job `shop-api`:
  - 4 stats: request rate, 5xx error ratio, p95 latency, p99 latency,
  - 6 time series: rate by route, rate by status, 5xx error ratio over time, 5xx errors by route, p50/p95/p99 latency, p95 latency by route.
- Rate and errors use `rate(http_requests_total[$__rate_interval])`, the error ratio counts only 5xx (4xx are client errors) and shows 0 when there is no error. Duration uses `histogram_quantile()` on `http_request_duration_seconds_bucket`.
- During the build Grafana was restarted with `docker compose restart grafana` from `~/monitoring`; its log shows the provisioning run, and the Grafana API returns the dashboard in the folder `Shop`. Evidence: [evidence-grafana-dashboard.md](../evidence/evidence-grafana-dashboard.md).

## Alertmanager

The repo file routes every alert to the receiver `null` and groups by `alertname` and `job` (group wait 30s, group interval 5m, repeat interval 4h). The file on the host was changed later and has more; this release leaves notification routing out on purpose.

## Configuration as code and checks

- The config files and the app files are the state of the host after the build, with the comments cleaned up and the Alertmanager exception above.
- Before start, every config is checked with the tool of its own pinned image: `promtool check config`, `amtool check-config`, and `docker compose config --quiet`. The Python files were checked with `py_compile` before the build.
- A change of `prometheus.yml` is loaded without restart over `POST /-/reload` (`--web.enable-lifecycle`).
- [tests/check-monitoring-stack.sh](../../tests/check-monitoring-stack.sh) repeats these checks and the checks of the running stack, including `shop-api` and the dashboard `shop-red` (provisioned, folder `Shop`, 10 panels). A later read-only check of the running stack shows six containers running, five targets `up` and the counters on `/metrics`; the script, run on the host on 2026-12-16, passed all 16 checks including the dashboard check.

## Limits of this design

Single VM, no high availability, app and monitoring on the same host, no TLS or authentication in front of the UIs and the app, firewall state unknown. The full list is in the README section [Maturity and limitations](../../README.md#maturity-and-limitations).
