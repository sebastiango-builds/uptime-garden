# Architecture overview

Uptime Garden is a lab for observability. The goal is a monitoring stack that can later watch an application and alert on it; this first release builds the base of that stack on one VM.

## Host

- One Debian 13 (trixie) VM `uptimegarden-n`, KVM guest, kernel 6.12.121+deb13-cloud-amd64.
- Two NICs in two lab networks (eth0 10.31.0.7/24, eth1 10.71.1.7/24). Details: [network plan](../network/network-plan.md).
- Docker CE 29.10.2 with the Compose plugin v5.8.1 (containerd v2.4.3, buildx v0.39.1), installed from the official Docker apt repository with a signed keyring. The work user `creator` is in the `docker` group. Evidence: [evidence-docker.md](../evidence/evidence-docker.md).

## Compose project

The whole stack lives in one project folder (`~/monitoring` on the host, [monitoring/](../../monitoring/) in this repo) with a fixed layout:

| path | content | mounted as |
|---|---|---|
| `compose.yaml` | the four services, project name `monitoring` | - |
| `prometheus/prometheus.yml` | scrape and alerting config | `/etc/prometheus` read-only |
| `alertmanager/alertmanager.yml` | routing and receivers | `/etc/alertmanager` read-only |
| `grafana/provisioning/datasources/prometheus.yml` | Prometheus data source | `/etc/grafana/provisioning` read-only |
| `.env` (local only, not in Git) | Grafana admin password | read by Compose |

## Containers

| service | image (pinned) | published port | data |
|---|---|---|---|
| prometheus | `prom/prometheus:v3.13.5` | 9090 | volume `prometheus-data`, retention 15 days |
| alertmanager | `prom/alertmanager:v0.33.1` | 9093 | volume `alertmanager-data` |
| grafana | `grafana/grafana:13.1.0` | 3000 | volume `grafana-data` |
| node-exporter | `prom/node-exporter:v1.11.1` | none (9100 inside the Compose network) | reads `/proc`, `/sys` and `/` of the host read-only, `pid: host` |

All four use `restart: unless-stopped`. Grafana starts after Prometheus (`depends_on`). The containers use the default network of the Compose project (bridge 172.18.0.1/16 on the host); `compose.yaml` defines no own network. Evidence: [evidence-monitoring-stack.md](../evidence/evidence-monitoring-stack.md).

## Data flow

```mermaid
flowchart LR
  P[Prometheus] -- scrape every 15s --> P
  P -- scrape --> A[Alertmanager]
  P -- scrape --> G[Grafana]
  P -- scrape --> N[node-exporter]
  P -- alerts --> A
  A -- all alerts --> X["receiver null (dropped)"]
  G -- data source, proxy access --> P
```

- Prometheus scrapes four pools every 15 seconds: `prometheus` (itself), `alertmanager`, `grafana` and `node`. During the build all four reported `up` with no error.
- Prometheus sends alerts to `alertmanager:9093` and loads rule files from `/etc/prometheus/rules/*.yml`. The `rules/` folder is empty on the host, so no alert rule exists yet; it is not in the repo.
- Grafana gets its data source from the provisioning file: name `Prometheus`, uid `prometheus`, `access: proxy` (the Grafana server queries Prometheus), default data source, not editable in the UI, `timeInterval` 15s like the scrape interval. Its health check answered `OK` during the build.
- Grafana: admin user `admin`, password from `.env`, sign-up disabled.

## Alertmanager

The repo file routes every alert to the receiver `null` and groups by `alertname` and `job` (group wait 30s, group interval 5m, repeat interval 4h). The host file has more (a Slack route and an inhibit rule; `amtool` reports 1 inhibit rule and 2 receivers); this release leaves the route out on purpose, it comes in the next release.

## Configuration as code and checks

- The four config files are the state of the host, with the exception above.
- Before start, every config is checked with the tool of its own pinned image: `promtool check config`, `amtool check-config`, and `docker compose config --quiet`. `compose.yaml` has 68 lines and no tabs.
- [tests/check-monitoring-stack.sh](../../tests/check-monitoring-stack.sh) repeats these checks and the checks of the running stack. It was run on the host after the build and passed.
- A read-only check about 25 hours later shows the same four containers with the same images and ports still running.

## Limits of this design

Single VM, no high availability, no TLS in front of the UIs, firewall state unknown. The full list is in the README section [Maturity and limitations](../../README.md#maturity-and-limitations).
