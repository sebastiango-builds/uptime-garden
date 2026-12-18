# Evidence: red-metrics

This page shows that Prometheus scrapes `shop-api` as a fifth job and that the RED view (request rate by status and p95 latency per route) can be queried while `loadgen` sends traffic.

## Claims covered

| # | claim |
|---|---|
| 1 | `prometheus.yml` with the fifth job `shop-api` passes `promtool check config` |
| 2 | The config is reloaded over `/-/reload` and all five scrape pools report `up` |
| 3 | After its start `loadgen` reaches `shop-api`; `Connection refused` happened only at the start |
| 4 | `loadgen` sends about 8 requests per second |
| 5 | The rate by status and the p95 latency per route can be queried from the histogram `http_request_duration_seconds` |

## Setup

- Host: `uptimegarden-n`, project folder `~/monitoring`.
- Part 1, the build: commands typed by hand from `~/monitoring`. The two PromQL results were copied by hand from the Prometheus web UI, reached through SSH port forwarding.
- Part 2, a later check on 2026-12-14 at 21:45:13 UTC: a read-only check script (`docker inspect`, `docker logs`, PromQL GET requests to the Prometheus API on `localhost`).
- Rights: a user in the `docker` group, no `sudo`.

## Result summary

PASS: the build commands show SUCCESS, a reload and five healthy pools, and every check of the later check reports `RESULT: PASS`.

## Explanation of the output

Output file: [outputs/red-metrics-output.txt](outputs/red-metrics-output.txt). Part 1 is the build, part 2 starts at the line `### host`.

### Part 1: the build

1. `promtool check config` on the host file `prometheus.yml` (41 lines) reports `SUCCESS`. Proves claim 1.
2. `POST /-/reload` prints `RELOADED`, and the targets API lists five scrape pools, `shop-api` among them, all `"health":"up"` with an empty `lastError`. Proves claim 2.
3. The two PromQL results, copied by hand from the UI, show traffic with status 200, 201 and 404 and a p95 latency for the three routes. Part 2 captures the same queries as script output.

### Part 2: the later check

1. `loadgen` started at 20:01:05 UTC and logged its 3 workers and three `Connection refused` lines in the same second. `loadgen` logs only failed requests, and the script counts `failed requests later than 10 s after the start: 0` up to 21:45:13 UTC, PASS. So the refusals happened only at the start, and `loadgen` reached `shop-api` without errors for 1 hour 44 minutes. Proves claim 3.
2. Rate by status over the last minute: 200 at about 5.96, 201 at about 1.56, 404 at about 0.27 and 500 at 0 requests per second, PASS. Proves claim 5 for the rate.
3. Total rate `7.777777777777777`, about 8 requests per second as designed (3 workers), PASS. Proves claim 4.
4. p95 per route over 5 minutes: `/api/products/{product_id}` about 0.50 s, `/api/orders` about 0.31 s, `/api/products` about 0.35 s, three routes, PASS. Proves claim 5 for the latency. The script removes the braces from its output, so the first route is printed as `/api/products/product_id`; the real label is the template with braces (see the counter lines in the [shop-api output](outputs/shop-api-output.txt)).

## Limitations

- The p95 values of part 2 are higher than the hand-copied values of part 1. `SLOW_RATE` makes 5 percent of the requests slow (0.3 to 1.2 s), so the 95th percentile lies at the edge of that share and moves between measurements. The values show that the queries work; they are no performance baseline.
- In the one-minute window of part 2 no order failed (500 at 0); failing orders show in the counters of the shop-api evidence.
- Part 2 queries the API on the host; the web UI itself is not part of the output.
- Part 2 shows the state of 2026-12-14, not the moment of the build.
