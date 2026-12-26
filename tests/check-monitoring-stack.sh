#!/usr/bin/env bash
# check-monitoring-stack.sh: repeat the checks of docs/evidence/ on the host that runs the stack.
# Read-only: it changes no file and no container.
#
# Usage: tests/check-monitoring-stack.sh [path-to-monitoring-folder]
#   default folder: ../monitoring relative to this script
# Needs: docker with the compose plugin, curl, a running stack, monitoring/.env with GRAFANA_ADMIN_PASSWORD.
# Exit codes: 0 all checks pass, 1 at least one check failed, 2 usage or missing prerequisite.
set -euo pipefail

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; }

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MON_DIR="${1:-$SCRIPT_DIR/../monitoring}"
[ -d "$MON_DIR" ] || { echo "ERROR: folder $MON_DIR not found" >&2; exit 2; }
MON_DIR="$(cd "$MON_DIR" && pwd)"   # absolute path, needed for the docker volume mounts
COMPOSE="$MON_DIR/compose.yaml"

[ -f "$COMPOSE" ] || { echo "ERROR: $COMPOSE not found" >&2; exit 2; }
command -v docker >/dev/null || { echo "ERROR: docker not found" >&2; exit 2; }
command -v curl >/dev/null || { echo "ERROR: curl not found" >&2; exit 2; }

# Image tags come from compose.yaml, so the check uses the same pinned versions as the stack.
image_of() { grep -m1 -oE "image: *$1:[^[:space:]]+" "$COMPOSE" | sed 's/^image: *//'; }
PROM_IMAGE="$(image_of 'prom/prometheus')"
AM_IMAGE="$(image_of 'prom/alertmanager')"
[ -n "$PROM_IMAGE" ] && [ -n "$AM_IMAGE" ] || { echo "ERROR: image tags not found in $COMPOSE" >&2; exit 2; }

FAILED=0
pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILED=1; }

# 1. Prometheus config
if docker run --rm -v "$MON_DIR/prometheus:/etc/prometheus:ro" --entrypoint promtool "$PROM_IMAGE" \
     check config /etc/prometheus/prometheus.yml >/dev/null; then
  pass "promtool check config"
else
  fail "promtool check config"
fi

# 2. Alertmanager config
if docker run --rm -v "$MON_DIR/alertmanager:/etc/alertmanager:ro" --entrypoint amtool "$AM_IMAGE" \
     check-config /etc/alertmanager/alertmanager.yml >/dev/null; then
  pass "amtool check-config"
else
  fail "amtool check-config"
fi

# 3. Compose file: valid and without tabs
if docker compose -f "$COMPOSE" config --quiet; then
  pass "docker compose config --quiet"
else
  fail "docker compose config --quiet"
fi
if grep -q "$(printf '\t')" "$COMPOSE"; then
  fail "compose.yaml contains tabs"
else
  pass "compose.yaml has no tabs"
fi

# 4. All six containers running
for svc in prometheus alertmanager grafana node-exporter shop-api loadgen; do
  if docker compose -f "$COMPOSE" ps --status running --services | grep -qx "$svc"; then
    pass "container $svc running"
  else
    fail "container $svc not running"
  fi
done

# 5. Prometheus targets: five pools including shop-api, all up
TARGETS="$(curl -s --max-time 5 'http://localhost:9090/api/v1/targets?state=active' || true)"
# grep finds nothing in the good case (no target down): '|| true' keeps pipefail from ending the script
UP_COUNT="$({ printf '%s' "$TARGETS" | grep -oE '"health":"up"' || true; } | wc -l)"
NOT_UP="$({ printf '%s' "$TARGETS" | grep -oE '"health":"(down|unknown)"' || true; } | wc -l)"
if [ "$UP_COUNT" -eq 5 ] && [ "$NOT_UP" -eq 0 ]; then
  pass "Prometheus targets: 5 up"
else
  fail "Prometheus targets: $UP_COUNT up, $NOT_UP not up (expected 5 up)"
fi
if printf '%s' "$TARGETS" | grep -q '"scrapePool":"shop-api"'; then
  pass "Prometheus target pool shop-api present"
else
  fail "Prometheus target pool shop-api missing"
fi

# 6. Grafana data source health and dashboard shop-red (password from .env, never printed)
ENV_FILE="$MON_DIR/.env"
if [ -r "$ENV_FILE" ]; then
  GRAFANA_ADMIN_PASSWORD="$(grep -m1 '^GRAFANA_ADMIN_PASSWORD=' "$ENV_FILE" | cut -d= -f2- || true)"
  HEALTH="$(curl -s --max-time 5 -u "admin:$GRAFANA_ADMIN_PASSWORD" http://localhost:3000/api/datasources/uid/prometheus/health || true)"
  # dashboard shop-red: provisioned from the files, in folder Shop, 10 panels
  DASH="$(curl -s --max-time 5 -u "admin:$GRAFANA_ADMIN_PASSWORD" http://localhost:3000/api/dashboards/uid/shop-red || true)"
  unset GRAFANA_ADMIN_PASSWORD
  if printf '%s' "$HEALTH" | grep -q '"status":"OK"'; then
    pass "Grafana data source prometheus: OK"
  else
    fail "Grafana data source prometheus: not OK"
  fi
  PANELS="$({ printf '%s' "$DASH" | grep -oE '"type":"(stat|timeseries)"' || true; } | wc -l)"
  if printf '%s' "$DASH" | grep -q '"uid":"shop-red"' \
     && printf '%s' "$DASH" | grep -q '"folderTitle":"Shop"' \
     && printf '%s' "$DASH" | grep -q '"provisioned":true' \
     && [ "$PANELS" -eq 10 ]; then
    pass "Grafana dashboard shop-red: provisioned, folder Shop, 10 panels"
  else
    fail "Grafana dashboard shop-red: missing or different ($PANELS panels)"
  fi
else
  fail "Grafana data source and dashboard: $ENV_FILE not readable"
fi

# 7. shop-api: health endpoint and RED counter on /metrics
SHOP_HEALTH="$(curl -s --max-time 5 http://localhost:8000/healthz || true)"
if printf '%s' "$SHOP_HEALTH" | grep -q '"status":"ok"'; then
  pass "shop-api /healthz: ok"
else
  fail "shop-api /healthz: not ok"
fi
METRICS="$(curl -s --max-time 5 http://localhost:8000/metrics || true)"
COUNTER_SERIES="$({ printf '%s\n' "$METRICS" | grep -E '^http_requests_total\{' || true; } | wc -l)"
if [ "$COUNTER_SERIES" -ge 1 ]; then
  pass "shop-api /metrics: $COUNTER_SERIES http_requests_total series"
else
  fail "shop-api /metrics: no http_requests_total series"
fi

# 8. SLO rules: file valid, and all 9 rules (6 recording, 3 alerts) loaded without an error
if docker run --rm -v "$MON_DIR/prometheus:/etc/prometheus:ro" --entrypoint promtool "$PROM_IMAGE" \
     check rules /etc/prometheus/rules/slo-shop-api.yml >/dev/null; then
  pass "promtool check rules"
else
  fail "promtool check rules"
fi
RULES="$(curl -s --max-time 5 http://localhost:9090/api/v1/rules || true)"
RULES_OK="$({ printf '%s' "$RULES" | grep -oE '"health":"ok"' || true; } | wc -l)"
RULES_BAD="$({ printf '%s' "$RULES" | grep -oE '"health":"(err|unknown)"' || true; } | wc -l)"
if [ "$RULES_OK" -eq 9 ] && [ "$RULES_BAD" -eq 0 ]; then
  pass "Prometheus rules: 9 loaded, health ok"
else
  fail "Prometheus rules: $RULES_OK ok, $RULES_BAD not ok (expected 9 ok)"
fi

# 9. Alertmanager: route decision for an SLO alert (nothing is sent) and the webhook secret in the container (never printed)
ROUTE="$(docker run --rm -v "$MON_DIR/alertmanager:/etc/alertmanager:ro" --entrypoint amtool "$AM_IMAGE" \
  config routes test --config.file=/etc/alertmanager/alertmanager.yml slo=shop-api-availability || true)"
if [ "$ROUTE" = "slack-alerts" ]; then
  pass "Alertmanager route: SLO alerts go to slack-alerts"
else
  fail "Alertmanager route: SLO alerts go to '$ROUTE' (expected slack-alerts)"
fi
if docker exec alertmanager test -r /run/secrets/slack_webhook_url; then
  pass "Alertmanager can read the webhook secret"
else
  fail "Alertmanager cannot read the webhook secret"
fi

if [ "$FAILED" -eq 0 ]; then echo "RESULT: PASS"; else echo "RESULT: FAIL"; fi
exit "$FAILED"
