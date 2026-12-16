# Uptime Garden

A lab monitoring stack (Prometheus, Alertmanager, Grafana, node-exporter) on one Debian VM, built with Docker Compose and kept as configuration as code.

## Scope

In scope (this release):

- One Debian 13 (trixie) VM `uptimegarden-n` as a KVM guest, with Docker CE and the Compose plugin from the official Docker apt repository.
- The Compose project `monitoring` with four containers and pinned image tags.
- The configuration files of the stack, as they ran on the host during the build, with one deliberate exception in Alertmanager.
- Config checks before start, a check script in `tests/`, and evidence of the checks in `docs/evidence/`.

Out of scope (this release):

- Any monitored application, alert rules, dashboards and notification routing.
- Provisioning of the VM itself (the VM and the Docker install were set up by hand).

## Architecture overview

One VM runs one Compose project. Prometheus scrapes itself, Alertmanager, Grafana and node-exporter; it sends alerts to Alertmanager; Grafana reads from Prometheus through a data source that is provisioned from a file. Only the three web UIs are published on the host (3000, 9090, 9093); node-exporter stays inside the Compose network.

```mermaid
flowchart LR
  subgraph vm["uptimegarden-n (Debian 13, Docker CE)"]
    subgraph cp["Compose project: monitoring"]
      P[Prometheus :9090]
      A[Alertmanager :9093]
      G[Grafana :3000]
      N[node-exporter :9100]
    end
  end
  P -- scrape --> N
  P -- scrape --> A
  P -- scrape --> G
  P -- scrape --> P
  P -- alerts --> A
  G -- queries --> P
```

Details: [docs/architecture/overview.md](docs/architecture/overview.md). Addresses and ports: [docs/network/network-plan.md](docs/network/network-plan.md).

## Tech stack

| component | version | why |
|---|---|---|
| Debian 13 (trixie) VM, KVM guest | kernel 6.12.121+deb13-cloud-amd64 | one small VM is enough for a single node lab |
| Docker CE with Compose plugin | Engine 29.10.2, Compose v5.8.1 | the whole stack is one `compose.yaml` in one project folder; installed from the official Docker apt repo with a signed keyring |
| Prometheus | v3.13.5 | collects the metrics by scraping and evaluates alert rules (none yet) |
| Alertmanager | v0.33.1 | receives alerts from Prometheus and groups them; in this release every alert goes to the `null` receiver |
| Grafana | 13.1.0 | UI for the metrics; its Prometheus data source comes from a provisioning file, not from clicks |
| node-exporter | v1.11.1 | host metrics of the VM for Prometheus; it reads `/proc`, `/sys` and `/` of the host read-only |

All image tags are pinned in [monitoring/compose.yaml](monitoring/compose.yaml), so a new pull gives the same versions.

## Repo structure

```
.
├── README.md, CHANGELOG.md            this file and the release notes
├── docs/
│   ├── architecture/overview.md       containers, versions, scrape pools, data flow
│   ├── evidence/                      one evidence page per topic, outputs in outputs/
│   ├── network/network-plan.md        IP plan of the VM, published ports, access path
│   └── troubleshooting/troubleshooting.md   issues seen during the build
├── monitoring/                        the Compose project folder (same layout as ~/monitoring on the host)
│   ├── compose.yaml
│   ├── .env.example                   placeholder for the Grafana admin password
│   ├── prometheus/prometheus.yml
│   ├── alertmanager/alertmanager.yml
│   └── grafana/provisioning/datasources/prometheus.yml
└── tests/check-monitoring-stack.sh    repeats the checks of the evidence
```

## Configuration and how to run or validate

Prerequisites: Docker CE with the Compose plugin, a user in the `docker` group (a new login is needed after the group change, see [troubleshooting](docs/troubleshooting/troubleshooting.md)).

The only secret is the Grafana admin password. It lives in `monitoring/.env` (mode 600), which is in `.gitignore`; `compose.yaml` refuses to start without it (`${GRAFANA_ADMIN_PASSWORD:?set it in .env}`). These steps are the ones used in the build, run from the `monitoring/` folder:

```bash
# 1. create the local .env with a random password (never commit it)
printf 'GRAFANA_ADMIN_PASSWORD=%s\n' "$(openssl rand -hex 16)" > .env && chmod 600 .env

# 2. check the configuration before start
docker run --rm -v "$PWD/prometheus:/etc/prometheus:ro" --entrypoint promtool prom/prometheus:v3.13.5 check config /etc/prometheus/prometheus.yml
docker run --rm -v "$PWD/alertmanager:/etc/alertmanager:ro" --entrypoint amtool prom/alertmanager:v0.33.1 check-config /etc/alertmanager/alertmanager.yml
docker compose config --quiet && echo COMPOSE_OK

# 3. start the stack
docker compose up -d

# 4. check the running stack (config checks, containers, targets, Grafana data source)
../tests/check-monitoring-stack.sh
```

The check script repeats the checks whose outputs are in [docs/evidence/](docs/evidence/). It was run on the host after the build and passed.

Access to the web UIs: Grafana on port 3000, Prometheus on 9090, Alertmanager on 9093, published on `0.0.0.0` of the VM. From the admin side the UIs are reached through an SSH tunnel over the jump host 10.31.0.10; Grafana, Prometheus and Alertmanager were opened successfully in the browser through SSH port forwarding (the lab runs nested in Proxmox). The lab addresses are private and reachable only through a VPN and SSH, which is why they are shared here; the address of the outer host is not the real one.

## Operations

Standard Docker Compose commands, run from `monitoring/` (not part of the evidence):

- Logs of one service: `docker compose logs <service>`
- Stop the stack: `docker compose down` keeps the three named volumes; `docker compose down -v` deletes them with all data.
- Backup: none of the volumes yet (see limitations).
- Rollback: check out the previous tag of this repo and run `docker compose up -d` again.

## Design decisions

| decision | reason | trade-off |
|---|---|---|
| Config files taken from the host into the repo, docs describe only what is in them | the repo is the configuration as code of what really ran | the files are the hand-typed state of the build, not generated or templated |
| `.env.example` with a placeholder, `.env` in `.gitignore` | keeps the Grafana admin password out of Git | the password has to be created on each host by hand |
| Ports 3000, 9090, 9093 published on `0.0.0.0`, access through an SSH tunnel as the intended path | the UIs are reachable for the admin without more components | the ports are open on both VM networks; access from the admin side is not proven |
| One check script in `tests/` that repeats the proven checks | the same checks can run again after every change | it needs a running stack on the host and was not run yet |
| Alertmanager in the repo keeps only the `null` receiver and the grouping; the Slack route comes in the next release | no notification route that was never tested | the repo file differs from the host file that the evidence checked |
| `--web.external-url` in `compose.yaml` kept as on the host | the file stays as it ran | the value is not documented further in this release |
| Tags in SemVer with `v`, first tag `v0.1.0` | major 0 marks a lab | none in this release |
| Lab IPs and the lab names stay in the docs | lab only, the addresses help to follow the network plan | the repo shows the lab address plan |

## Evidence

- [docs/evidence/evidence-docker.md](docs/evidence/evidence-docker.md): Docker CE install, service, group, `hello-world`, versions
- [docs/evidence/evidence-monitoring-stack.md](docs/evidence/evidence-monitoring-stack.md): pinned images, config checks, containers and ports, targets `up`, Grafana data source health

## Troubleshooting

Known issues from the build and their fixes: [docs/troubleshooting/troubleshooting.md](docs/troubleshooting/troubleshooting.md).

## Maturity and limitations

This is a lab: one VM, one node, no high availability, configuration typed by hand.

- The repo `alertmanager.yml` (shortened on purpose) was not checked with `amtool` during the build; the evidence output shows the host file with 1 inhibit rule and 2 receivers.
- The host firewall state is unknown; the published ports listen on `0.0.0.0`.
- No alert rules yet (`prometheus/rules/` is empty on the host), so no alert was fired and no notification was sent.
- Data is stored in three named volumes; no restart or restore test was done.
- Default route (via 10.71.1.1) and the container state about 25 hours later come only from a later read-only check, not from the build log.

What production would add: TLS and authentication in front of the UIs instead of open ports, a firewall that allows the ports only from the admin network, tested backups of the volumes, alert rules with tested routing, and the checks in CI.

Ideas for later (not built): a demo app with a database and its own metrics, RED, USE and database dashboards, a load generator, an SLO with burn-rate alerts and notification routing, rule tests, certificate expiry probing.

## Release

Release `v0.1.0`: Uptime Garden, monitoring stack base. Changes: [CHANGELOG.md](CHANGELOG.md).
