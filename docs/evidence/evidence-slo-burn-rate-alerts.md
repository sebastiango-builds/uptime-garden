# Evidence: slo-burn-rate-alerts

This page shows that the SLO rules of `shop-api` are valid and loaded, that an error burst makes all three burn-rate alerts fire, and that the fast and the medium alert end after the burst.

## Claims covered

| # | claim |
|---|---|
| 1 | The rule file passes `promtool check rules` with 9 rules (6 recording rules, 3 alerts) |
| 2 | Prometheus loads the rules by a reload over HTTP, all 9 with health `ok` |
| 3 | One variable (`SHOP_ERROR_RATE=1.0`) starts the error burst; without it the default 0.02 is back |
| 4 | During the burst about 20 % of all requests failed |
| 5 | All three alerts fired: fast at 17:56:35, slow at 17:58:50, medium at 18:04:20 UTC |
| 6 | The fast alert fired about 23 minutes after the start of the burst |
| 7 | After the burst the fast alert ended first, then the medium alert |

## Setup

- Host: `uptimegarden-n`, project folder `~/monitoring` of user `creator`.
- Test date: 2026-12-25.
- How it was run: part 1 is an excerpt of the terminal log of the build, commands typed by hand. Part 2 is a read-only check script, run once at 20:06:09 UTC: HTTP GET range queries to Prometheus on `localhost:9090` for the time since 17:00 UTC, step 15 s.
- Rights: user `creator` through the `docker` group, no `sudo`.

## Result summary

PASS for the seven claims above. The end of the slow alert is not shown: it was still firing when part 2 ran (see limitations).

## Explanation of the output

Output file: [outputs/slo-burn-rate-alerts-output.txt](outputs/slo-burn-rate-alerts-output.txt). Part 1 has the sections that start with `### build`, part 2 starts at the line `=== evidence slo-burn-rate-alerts ...`.

### Part 1: the build

1. Rule file: `promtool check rules` in the running container reports `SUCCESS: 9 rules found`. Proves claim 1. The rules are in [slo-shop-api.yml](../../monitoring/prometheus/rules/slo-shop-api.yml).
2. `POST /-/reload` prints `RELOAD_OK`, then the rules API lists the 3 alerts (`inactive`) and the 6 recording rules, all with `"health": "ok"`. Proves claim 2.
3. Error burst: `SHOP_ERROR_RATE=1.0 docker compose up -d shop-api` starts the container again, and `printenv ERROR_RATE` prints `1.0`. Later `docker compose up -d shop-api` without the variable gives `0.02`. Proves claim 3.
4. First the slow alert is `pending`, active since 17:43:50 UTC. With `for: 15m` it fires at 17:58:50, the start time shown later by Alertmanager.
5. `amtool alert query` shows the fast alert (since 17:56:35) and the medium alert (since 18:04:20) as `active`; the query for inhibited alerts shows the slow alert (since 17:58:50) as `suppressed`. Suppressed means that it fires in Prometheus and Alertmanager holds back the message. Proves claim 5.
6. After the error rate went back, only the medium alert is `active` and the slow alert is still `suppressed`; the fast alert is gone.

### Part 2: the later check

1. Start times of the `shop-api` process: 17:33:40 and 18:52:49 UTC. These are the two container starts of part 1, so the burst lasted about 79 minutes. The fast alert fired 22 min 55 s after the first one: the 1h window has to rise above 7.2 % first, then `for: 2m` follows. Proves claim 6.
2. The recorded 5xx ratio over 5 minutes (one value every 10 minutes is printed) is below 0.5 % before the burst, about 20 % during it (mean 0.2011, highest 0.2195 over all samples of 0.15 or more) and below 1 % after it. All orders failed, and orders are about a fifth of the traffic. `RESULT: PASS`. Proves claim 4.
3. First and last firing sample of each alert, without interruptions: fast 17:56:45 to 18:56:00 and medium 18:04:30 to 19:18:45 UTC, both `ended`, `RESULT: PASS`. Proves claim 7. The first samples are up to 15 seconds later than the start times of part 1, because the query has a step of 15 s.
4. The slow alert fires from 17:59:00 and still fires at 20:06:00 UTC, `RESULT: INFO`.

### Dashboard during the burst

![RED dashboard during the error burst](../images/grafana-red-error-burst.png)

The dashboard `shop-api RED` over the last 3 hours: the 5xx error ratio rises to about 20 % and drops back later; all 5xx errors come from `/api/orders`. The times are display times of the browser.

![Latency panels of the RED dashboard](../images/grafana-red-latency.png)

The latency panels for the same time range show no visible step during the burst.

## Limitations

- The end of the slow alert is not proven. It still fired 73 minutes after the end of the burst, because its 1d and 2h windows still held the errors.
- The 30-day objective itself was not measured. The 6h and 1d windows held only the traffic of one session, so the medium and slow alert reacted faster than they would with a full day of normal traffic.
- The burst was made on purpose with a failure rate of 100 % for orders. Smaller or slower error rates were not tested.
- The rules were checked for syntax and seen in one live demo; there are no rule unit tests.
