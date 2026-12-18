# Evidence: monitoring-stack

This page shows that the Compose project `monitoring` runs Prometheus, Alertmanager, Grafana and node-exporter with pinned images, that its configuration passes the checks, that all scrape targets are up and that Grafana reaches Prometheus.

## Claims covered

| # | claim |
|---|---|
| 1 | Four images pinned: prometheus v3.13.5, alertmanager v0.33.1, grafana 13.1.0, node-exporter v1.11.1 |
| 2 | Compose project `monitoring` runs four containers |
| 3 | `prometheus.yml` passes `promtool check config` |
| 4 | `alertmanager.yml` passes `amtool check-config`; the output (1 inhibit rule, 2 receivers) shows the host file |
| 5 | `compose.yaml` passes `docker compose config --quiet`, 68 lines, no tabs |
| 6 | Only 3000, 9090, 9093 are published (0.0.0.0 and [::]); node-exporter 9100 stays internal |
| 7 | Prometheus scrapes four pools (prometheus, alertmanager, grafana, node), all `up`, no error |
| 8 | Grafana data source provisioned from a file, health `OK` |

## Setup

- Host: `uptimegarden-n`, project folder `~/monitoring` of user `creator`.
- Test date: 2026-12-12 (same session as the docker evidence).
- How it was run: commands typed by hand during the build from `~/monitoring`; the output is a plain text excerpt of the terminal log of the build, no extra script. The checks run the tools inside the pinned images (`--entrypoint promtool`, `--entrypoint amtool`) with the config folders mounted read-only.
- Rights: user `creator` through the `docker` group, no `sudo`. The Grafana health call uses the admin password from the local `.env`, which does not appear in the output.

## Result summary

PASS: every check in the output succeeds and every claim above is shown directly.

## Explanation of the output

Output file: [outputs/monitoring-stack-output.txt](outputs/monitoring-stack-output.txt). The sections are named by the command that starts them.

1. `docker pull -q` of the four images: each image is pulled by its full tag, the same tags as in [monitoring/compose.yaml](../../monitoring/compose.yaml). Proves claim 1.
2. `promtool check config`: `SUCCESS: /etc/prometheus/prometheus.yml is valid prometheus config file syntax`. Proves claim 3 for the file in the repo, which is the host file.
3. `amtool check-config`: `SUCCESS`, found `global config`, `route`, `1 inhibit rules`, `2 receivers`, `0 templates`. This is the host file. The repo file [monitoring/alertmanager/alertmanager.yml](../../monitoring/alertmanager/alertmanager.yml) is shortened on purpose: it keeps only the `null` receiver and the grouping, so the counts in the output do not describe the repo file. Proves claim 4 for the host state only.
4. `grep -c '' compose.yaml` and the tab search: `68` lines and `NO_TABS`. `docker compose config --quiet` prints `COMPOSE_OK`. Proves claim 5.
5. `docker compose ps`: four containers `alertmanager`, `grafana`, `node-exporter`, `prometheus`, all `Up`. Published: `0.0.0.0:9093`, `0.0.0.0:3000`, `0.0.0.0:9090` (and the same on `[::]`); `node-exporter` shows only `9100/tcp` without a host binding. Proves claim 2 and 6.
6. Targets API (`/api/v1/targets?state=active`): four scrape pools `alertmanager`, `grafana`, `node`, `prometheus`, each with `"health":"up"` and an empty `lastError`. Proves claim 7.
7. Grafana data source health (`/api/datasources/uid/prometheus/health`): `"status":"OK"`, `"message":"Successfully queried the Prometheus API."`. The `uid` `prometheus` is the one set in [the provisioning file](../../monitoring/grafana/provisioning/datasources/prometheus.yml), so the data source comes from the file and it works. Proves claim 8.

## Limitations

- The shortened repo `alertmanager.yml` was not checked with `amtool` during the build; the output shows the host file.
- All checks run on the host itself (`localhost`). From the admin side, Grafana, Prometheus and Alertmanager were opened successfully in the browser through SSH port forwarding (the lab runs nested in Proxmox).
- The host firewall state is unknown; the published ports listen on 0.0.0.0.
- No restart test: the named volumes are configured, but the output does not show data surviving a restart.
- No alert rules exist yet (`rules/` does not exist yet) and no notification was sent; Alertmanager routing is not tested.
- The check script `tests/check-monitoring-stack.sh` repeats these checks; it was run on the host after the build and passed.
