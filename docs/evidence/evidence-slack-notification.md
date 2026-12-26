# Evidence: slack-notification

This page shows that Alertmanager routes the SLO alerts to Slack with the webhook URL from a Compose secret, that Slack accepted the notifications, and that a page alert holds back the ticket alert.

## Claims covered

| # | claim |
|---|---|
| 1 | The webhook file has mode 640 and group 65534, and the Alertmanager container can read it |
| 2 | `alertmanager.yml` passes `amtool check-config` with 1 inhibit rule and 2 receivers |
| 3 | Compose accepts the file with the secret, and only the Alertmanager container is started again |
| 4 | Alerts with the SLO label are routed to Slack, an alert without it to the receiver `null` |
| 5 | Notifications were delivered to Slack, none failed |
| 6 | Slack also gets a message when an alert is resolved |
| 7 | While a `page` alert fires, the `ticket` alert of the same SLO is held back; it is sent when the last page alert is over |

## Setup

- Host: `uptimegarden-n`, project folder `~/monitoring` of user `creator`.
- Test date: 2026-12-25.
- How it was run: part 1 is an excerpt of the terminal log of the build, commands typed by hand. Part 2 is a read-only check script, run once at 20:05:58 UTC: `amtool config routes test`, which only evaluates the config, and HTTP GET range queries to Prometheus on `localhost:9090`.
- Rights: user `creator` through the `docker` group; `sudo` only for the group change of the webhook file. The content of the webhook file was not printed, only its size.

## Result summary

PASS: claims 1 to 5 are shown directly by the output, claims 6 and 7 partly by comparing the times of alerts and notifications.

## Explanation of the output

Output file: [outputs/slack-notification-output.txt](outputs/slack-notification-output.txt). Part 1 has the sections that start with `### build`, part 2 starts at the line `=== evidence slack-notification ...`.

### Part 1: the build

1. Webhook file: 81 bytes, first mode 600, then group 65534 and mode 640. `wc -c /run/secrets/slack_webhook_url` in the container also returns 81, so the container can read it. Proves claim 1.
2. `amtool check-config` reports `SUCCESS` with `1 inhibit rules` and `2 receivers`, as in [alertmanager.yml](../../monitoring/alertmanager/alertmanager.yml). Proves claim 2.
3. `docker compose config --quiet` prints `COMPOSE_OK`; after `docker compose up -d` the container `alertmanager` is `Started`, the other five are `Running`. Proves claim 3.
4. A manual test alert is added with `amtool`. The Slack counters right after it are all 0, so nothing was sent before that moment.
5. While the fast and the medium alert (both `severity: page`) are `active`, the slow alert (`severity: ticket`) is `suppressed`. Proves the first half of claim 7.

### Part 2: the later check

1. `amtool config routes test`: the label `slo=shop-api-availability` leads to `slack-alerts`, another alert to `null`, both `RESULT: PASS`. Proves claim 4.
2. The counter `alertmanager_notifications_total{integration="slack"}` goes from 0 to 7, and the counter for failed notifications stays at 0 in all 744 samples. Proves claim 5. Of the 7 notifications, 2 were tests before the error burst (17:31 and 17:36 UTC) and 5 belong to the burn-rate alerts. The times fit the alerts (alert times from the [slo-burn-rate-alerts output](outputs/slo-burn-rate-alerts-output.txt)):

| counter | time (UTC) | fits to |
|---|---|---|
| 1, 2 | 17:31:15, 17:36:15 | test alert, sent and resolved |
| 3 | 17:57:15 | fast alert fires (17:56:35) |
| 4 | 18:05:00 | medium alert fires (18:04:20) |
| 5 | 18:57:15 | fast alert is over (last sample 18:56:00) |
| 6, 7 | 19:19:30, 19:20:00 | medium alert is over (last sample 19:18:45), slow alert is sent |

3. There is no notification near 17:58:50, when the slow alert started to fire, and two notifications when the medium alert ended. This supports claims 6 and 7. The operator saw the matching messages in the Slack channel, firing and resolved, the slow alert only at the end of the medium alert.

### Alertmanager status

![Alertmanager status page](../images/alertmanager-status.png)

Status page of Alertmanager: version 0.33.1, cluster status `ready`.

## Limitations

- The two counters together show how many notifications were sent without an error and when, not their text. The assignment in the table comes from the times. The Slack channel itself is not shown here, because the screenshot has personal data; its content is confirmed by the operator.
- The links in the messages use 10.81.0.2, which is not an address of the VM, and were not tested.
- The route to `null` was evaluated from the config; no real alert without the SLO label was sent.
- What happens when Slack cannot be reached, and the repeat after 4 hours, were not tested.
- The output does not show why group 65534 is needed; it shows only that the container can read the file with it.
