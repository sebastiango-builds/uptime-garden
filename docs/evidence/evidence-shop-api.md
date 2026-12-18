# Evidence: shop-api

This page shows that the demo service `shop-api` builds, runs with its port published, answers as designed and counts its requests as RED metrics, and that the Compose project runs six containers.

## Claims covered

| # | claim |
|---|---|
| 1 | The `shop-api` image builds from `monitoring/app/` |
| 2 | The container `shop-api` runs with port 8000 published on `0.0.0.0` and `[::]` |
| 3 | The endpoints answer 200, 200 and 404 as designed (404 outside the product IDs 1 to 20) |
| 4 | `/metrics` counts requests by method, route template and status; the route label is the template, not the raw path |
| 5 | Orders answer 201, a share of them fails with 500 |
| 6 | The Compose project `monitoring` runs six containers, `shop-api:1.1.0` and `shop-loadgen:1.1.0` among them |
| 7 | The checks of the running stack pass: Prometheus and Alertmanager ready, Grafana database ok, five targets `up` including `shop-api`, `/healthz` ok, counters on `/metrics` |

## Setup

- Host: `uptimegarden-n`, project folder `~/monitoring`.
- Part 1, the build: commands typed by hand from `~/monitoring`; the output is a plain text excerpt of the terminal log of the build.
- Part 2, a later check on 2026-12-14 at 21:39:51 UTC: a read-only check script (`docker ps` and `curl` to `localhost`); `tests/check-monitoring-stack.sh` repeats its checks of the running stack and of `shop-api` (Grafana through the data source health instead of `/api/health`).
- Rights: a user in the `docker` group, no `sudo`.

## Result summary

PASS: the build commands show the expected answers, and every check of the later check reports `RESULT: PASS`.

## Explanation of the output

Output file: [outputs/shop-api-output.txt](outputs/shop-api-output.txt). Part 1 is the build, part 2 starts at the line `### host`.

### Part 1: the build

1. `docker compose build shop-api` ends with `Image shop-api:1.0.0 Built`: the image builds from `monitoring/app/`. Proves claim 1. This is the first build; the stack runs the later tag `1.1.0` (part 2).
2. `docker compose ps shop-api` shows `0.0.0.0:8000->8000/tcp, [::]:8000->8000/tcp`. Proves claim 2.
3. The curl loop over `/`, `/api/products/3` and `/api/products/99` returns 200, 200 and 404 with `product not found`. Proves claim 3.
4. The `/metrics` lines carry the labels `method`, `route` and `status`; the route is the template `/api/products/{product_id}`, and the two requests to products 3 and 99 share one duration series. Proves claim 4.
5. The last lines show `loadgen` starting with 3 workers and `Connection refused`, because `shop-api` was not up yet (see [troubleshooting](../troubleshooting/troubleshooting.md)). The red-metrics evidence shows that this happened only at the start.

### Part 2: the later check

1. The container list shows six containers of the project, `running containers: 6`, PASS. `shop-api` and `loadgen` are up 2 hours, the four base containers 2 days. Proves claim 6.
2. The image check shows `shop-api shop-api:1.1.0` and `loadgen shop-loadgen:1.1.0`, PASS. Proves claim 6.
3. Four stack checks: Prometheus `Ready`, Alertmanager `OK`, Grafana `"database": "ok"`, five scrape pools `up` with an empty `lastError`, `shop-api` among them, `/healthz` returns `{"status":"ok"}`, and `/metrics` has 5 counter series. All PASS. Proves claim 7.
4. The counter series include `method="POST",route="/api/orders",status="500"` with 175 requests next to 9286 with status 201: the configured share of failing orders shows in real traffic. Proves claim 5. The series by route template confirm claim 4 under load.

## Limitations

- Part 2 shows the state of 2026-12-14, not the moment of the build. The containers were not rebuilt in between.
- The checks of part 2 ran as a separate read-only script; `tests/check-monitoring-stack.sh` repeats them and was run on the host on 2026-12-14 and passed.
- Port 8000 is published on all addresses without authentication; reachability from outside the lab network was not tested.
- The share of failing orders is shown as counted requests, not as an exact rate; the setting comes from `ERROR_RATE` in [monitoring/compose.yaml](../../monitoring/compose.yaml).
