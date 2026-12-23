# Uptime Garden

A lab for observability on one Debian VM: a monitoring stack (Prometheus, Alertmanager, Grafana, node-exporter), a small demo service with RED metrics and a load generator, and a Grafana RED dashboard provisioned from files, all in one Docker Compose project kept as configuration as code.

## Scope

In scope (this release):

- One Debian 13 (trixie) VM `uptimegarden-n` as a KVM guest, with Docker CE and the Compose plugin from the official Docker apt repository.
- The Compose project `monitoring` with six containers: the monitoring stack with pinned image tags, and `shop-api` and `loadgen` built from `monitoring/app/`.
- `shop-api`: a small FastAPI service that simulates a shop and exposes RED metrics (rate, errors, duration) on `/metrics`.
- `loadgen`: a load generator that sends a steady mix of requests to `shop-api`.
- A fifth Prometheus scrape job for `shop-api`, and queries for the request rate by status and the p95 latency per route.
- The Grafana dashboard `shop-api RED` (uid `shop-red`, 10 panels for rate, errors and duration of `shop-api`) and its dashboard provider, both provisioned from files in `monitoring/grafana/provisioning/dashboards/`.
- Config checks before start, a check script in `tests/`, and evidence of the checks in `docs/evidence/`.

Out of scope (this release):

- Alert rules and notification routing.
- Dashboards other than the RED dashboard of `shop-api`.
- A database behind `shop-api`.
- Provisioning of the VM itself (the VM and the Docker install were set up by hand).

## Architecture overview

One VM runs one Compose project. `loadgen` sends requests to `shop-api` over the Compose network. Prometheus scrapes `shop-api`, itself, Alertmanager, Grafana and node-exporter; it sends alerts to Alertmanager; Grafana reads from Prometheus through a data source that is provisioned from a file, and loads the RED dashboard from the dashboard files at startup. The web UIs (3000, 9090, 9093) and `shop-api` (8000) are published on the host; node-exporter stays inside the Compose network.

```mermaid
flowchart LR
  subgraph vm["uptimegarden-n (Debian 13, Docker CE)"]
    subgraph cp["Compose project: monitoring"]
      L[loadgen]
      S[shop-api :8000]
      P[Prometheus :9090]
      A[Alertmanager :9093]
      G[Grafana :3000]
      N[node-exporter :9100]
    end
  end
  L -- HTTP requests --> S
  P -- scrape /metrics --> S
  P -- scrape --> N
  P -- scrape --> A
  P -- scrape --> G
  P -- scrape --> P
  P -- alerts --> A
  G -- queries --> P
  F[dashboard files] -- provisioned at startup --> G
```

Details: [docs/architecture/overview.md](docs/architecture/overview.md). Addresses and ports: [docs/network/network-plan.md](docs/network/network-plan.md).

## Tech stack

| component | version | why |
|---|---|---|
| Debian 13 (trixie) VM, KVM guest | kernel 6.12.121+deb13-cloud-amd64 | one small VM is enough for a single node lab |
| Docker CE with Compose plugin | Engine 29.10.2, Compose v5.8.1 | the whole lab is one `compose.yaml` in one project folder; installed from the official Docker apt repo with a signed keyring |
| Prometheus | v3.13.5 | collects the metrics by scraping, also from `shop-api`, and answers the RED queries |
| Alertmanager | v0.33.1 | receives alerts from Prometheus and groups them; in this release every alert goes to the `null` receiver |
| Grafana | 13.1.0 | UI for the metrics; its Prometheus data source and the RED dashboard come from provisioning files, not from clicks |
| node-exporter | v1.11.1 | host metrics of the VM for Prometheus; it reads `/proc`, `/sys` and `/` of the host read-only |
| Python | 3.13 (`python:3.13-slim` base image) | small base image for the demo service and the load generator |
| FastAPI, uvicorn | 0.136.1, 0.47.0 | a small async web service with little code |
| prometheus-client | 0.25.0 | counter and histogram for the RED metrics, served on `/metrics` |

All image tags are pinned in [monitoring/compose.yaml](monitoring/compose.yaml) and the Python packages in [monitoring/app/requirements.txt](monitoring/app/requirements.txt), so a new build gives the same versions.

## Repo structure

```
.
├── README.md, CHANGELOG.md            this file and the release notes
├── docs/
│   ├── architecture/overview.md       containers, versions, scrape pools, data flow
│   ├── evidence/                      one evidence page per topic, outputs in outputs/
│   ├── network/network-plan.md        IP plan of the VM, published ports, access path
│   └── troubleshooting/troubleshooting.md   issues seen during the builds
├── monitoring/                        the Compose project folder (same layout as ~/monitoring on the host)
│   ├── compose.yaml
│   ├── .env.example                   placeholder for the Grafana admin password
│   ├── app/                           shop-api and loadgen: main.py, loadgen.py, requirements.txt, Dockerfile
│   ├── prometheus/prometheus.yml
│   ├── alertmanager/alertmanager.yml
│   └── grafana/provisioning/
│       ├── datasources/prometheus.yml
│       └── dashboards/            dashboards.yml (provider) and shop-red.json (RED dashboard)
└── tests/check-monitoring-stack.sh    repeats the checks of the evidence
```

## Configuration and how to run or validate

Prerequisites: Docker CE with the Compose plugin, a user in the `docker` group (a new login is needed after the group change, see [troubleshooting](docs/troubleshooting/troubleshooting.md)).

The only secret is the Grafana admin password. It lives in `monitoring/.env` (mode 600), which is in `.gitignore`; `compose.yaml` refuses to start without it (`${GRAFANA_ADMIN_PASSWORD:?set it in .env}`). The share of failing orders of `shop-api` can be set with `SHOP_ERROR_RATE` in the same file (default 0.02). These steps are the ones used in the builds, run from the `monitoring/` folder:

```bash
# 1. create the local .env with a random password (never commit it)
printf 'GRAFANA_ADMIN_PASSWORD=%s\n' "$(openssl rand -hex 16)" > .env && chmod 600 .env

# 2. check the configuration before start
docker run --rm -v "$PWD/prometheus:/etc/prometheus:ro" --entrypoint promtool prom/prometheus:v3.13.5 check config /etc/prometheus/prometheus.yml
docker run --rm -v "$PWD/alertmanager:/etc/alertmanager:ro" --entrypoint amtool prom/alertmanager:v0.33.1 check-config /etc/alertmanager/alertmanager.yml
docker compose config --quiet && echo COMPOSE_OK

# 3. build the app images and start the stack
docker compose up -d --build

# 4. after a change of prometheus.yml: reload without restart
curl -s -X POST localhost:9090/-/reload

# 4b. after a change of the dashboard files: Grafana re-reads the folder every 30 s; a restart provisions at once
docker compose restart grafana

# 5. check the app by hand
for p in / /api/products/3 /api/products/99; do curl -s -w ' -> %{http_code}\n' localhost:8000$p; done
curl -s localhost:8000/metrics | grep -E '^http_request(s_total|_duration_seconds_count)'

# 6. check the running stack (config checks, containers, targets, Grafana data source and dashboard, shop-api)
../tests/check-monitoring-stack.sh
```

The check script repeats the checks whose outputs are in [docs/evidence/](docs/evidence/). It was run on the host on 2026-12-16 and passed (16 of 16 checks, including the dashboard check).

RED queries in the Prometheus UI (`http://localhost:9090` on the VM, or through the SSH tunnel in the [network plan](docs/network/network-plan.md)):

```
sum by (status) (rate(http_requests_total[1m]))
histogram_quantile(0.95, sum by (le, route) (rate(http_request_duration_seconds_bucket[5m])))
```

## Operations

Standard Docker Compose commands, run from `monitoring/` (not part of the evidence):

- Logs of one service: `docker compose logs <service>`
- Stop the stack: `docker compose down` keeps the three named volumes; `docker compose down -v` deletes them with all data.
- Backup: none of the volumes yet (see limitations).
- Rollback: check out the previous tag of this repo and run `docker compose up -d --build` again.

## Design decisions

| decision | reason | trade-off |
|---|---|---|
| Config files and app code taken from the host into the repo, docs describe only what is in them | the repo is the configuration as code of what really ran | the files were typed by hand on the host; only the comments were cleaned up afterwards |
| `shop-api` and `loadgen` in the same Compose project as the monitoring stack | the whole lab stays one `compose.yaml`; Prometheus reaches the app by service name | app and monitoring share one host and fail together |
| One image build context for both `shop-api` and `loadgen` | one Dockerfile, one set of pinned dependencies | the load generator image carries the app code too |
| Route templates as metric labels, `/metrics` and `/healthz` left out | every product ID does not create a new time series; only real traffic is counted | raw paths are not visible in the metrics |
| One uvicorn process, app runs as an unprivileged user | the default registry of prometheus-client needs a single process; no root in the container | no scaling inside the container |
| `.env.example` with a placeholder, `.env` in `.gitignore` | keeps the Grafana admin password out of Git | the password has to be created on each host by hand |
| Ports 3000, 9090, 9093 and 8000 published on `0.0.0.0`, the UIs reached through an SSH tunnel over the jump host | the UIs and the app are reachable for the admin without more components | the ports are open on both VM networks; no filter in front of them is proven |
| Alertmanager in the repo keeps only the `null` receiver and the grouping; notification routing comes in a later release | no notification route that was never tested | the repo file differs from the file on the host |
| One check script in `tests/`, extended with the `shop-api` target, a `/metrics` check and a check of the dashboard `shop-red` | the same checks can run again after every change | it needs a running stack on the host |
| RED dashboard as a JSON file with a file provider, not built in the UI | the dashboard is versioned in Git and comes back the same after a rebuild | every change is a file edit; the JSON is long to read in a review |
| Provider with `disableDeletion: true` and `allowUiUpdates: false` | the file stays the only source of the dashboard | quick experiments in the UI cannot be saved |
| No change to `compose.yaml` for the dashboard | the whole `grafana/provisioning` folder is already mounted read-only into Grafana | a new file in the folder is picked up without a review of the mount |
| Dashboard queries only on the two existing `shop-api` metrics, with `$__rate_interval` | no new metric or exporter is needed | the panels show only what `shop-api` records itself |
| `--web.external-url` in `compose.yaml` kept as on the host | the file stays as it ran | the address is not one of the VM addresses; links in alerts are not tested |
| Tags in SemVer with `v`, this release `v0.3.0` | new features, nothing removed: minor step; major 0 marks a lab | none in this release |
| Lab IPs and the lab names stay in the docs | lab only, the addresses help to follow the network plan | the repo shows the lab address plan |

## Evidence

- [docs/evidence/evidence-docker.md](docs/evidence/evidence-docker.md): Docker CE install, service, group, `hello-world`, versions
- [docs/evidence/evidence-monitoring-stack.md](docs/evidence/evidence-monitoring-stack.md): pinned images, config checks, containers and ports, targets `up`, Grafana data source health
- [docs/evidence/evidence-shop-api.md](docs/evidence/evidence-shop-api.md): image build, published port, endpoint answers, counters on `/metrics`, six containers, stack checks
- [docs/evidence/evidence-red-metrics.md](docs/evidence/evidence-red-metrics.md): fifth scrape job, config check and reload, load generator traffic, rate by status and p95 latency per route
- [docs/evidence/evidence-grafana-dashboard.md](docs/evidence/evidence-grafana-dashboard.md): dashboard provisioning at startup, search and dashboard API, panel queries with data

## Troubleshooting

Known issues from the builds and their fixes: [docs/troubleshooting/troubleshooting.md](docs/troubleshooting/troubleshooting.md).

## Maturity and limitations

This is a lab: one VM, one node, no high availability, configuration typed by hand.

- The content of `compose.yaml`, the app files and `prometheus.yml` was typed in an editor on the host; the repo files are copies of the host files after the build, with the comments cleaned up. The build log shows the commands and their results, not the file content.
- The repo `alertmanager.yml` keeps only the `null` receiver on purpose and differs from the later file on the host, which has a Slack route and inhibit rules that were not loaded; the repo file was not checked with `amtool` during the builds.
- The published ports (3000, 9090, 9093, 8000) listen on all interfaces without authentication. The host firewall state is unknown; reachability only through the lab VPN and SSH is a design statement, not tested from outside.
- The access to the web UIs through SSH port forwarding is confirmed by the operator; the working forwarding command is not captured as command output.
- The p95 latency values depend on the random slow share of `shop-api`; they show that the queries work and are no performance baseline.
- No alert rules yet (`prometheus/rules/` does not exist), so no alert was fired and no notification was sent.
- Data is stored in three named volumes; no restart or restore test was done.
- The RED dashboard: provisioning and the API answers are shown, and 3 of the 10 panel queries (request rate, 5xx error ratio, p95 latency) were run and return data; the other panels were not checked one by one. Deleting or editing the dashboard in the UI is disabled by configuration, not tried.
- The repo copy of `shop-red.json` has shorter description texts than the file on the host; apart from that it is the file taken from the host after the build.

What production would add: TLS and authentication in front of the UIs and the app instead of open ports, a firewall that allows the ports only from the admin network, tested backups of the volumes, alert rules with tested routing, and the checks in CI.

Ideas for later (not built): a database behind `shop-api`, an in-flight requests gauge, an SLO with error budget and burn-rate alerts, notification routing, a live alert demo, rule tests, USE and database dashboards, and certificate checks with a blackbox exporter.

## Release

Release `v0.3.0`: Uptime Garden: observability part 2. Changes: [CHANGELOG.md](CHANGELOG.md).
