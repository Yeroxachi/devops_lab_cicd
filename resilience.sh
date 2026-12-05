#!/usr/bin/env bash
# Persistence after container replacement + controlled database outage/recovery.
set -euo pipefail
base=${BASE_URL:-http://localhost:8080}
ts() { date -u +%Y-%m-%dT%H:%M:%SZ; }
code_of() { curl -sS -o /dev/null -w '%{http_code}' "$base$1"; }

marker="persist-$(date +%s)-$RANDOM"
curl -fsS -H 'Content-Type: application/json' \
  -d "{\"title\":\"$marker\"}" "$base/tasks" >/dev/null
echo "$(ts) created task $marker"

echo "$(ts) replacing containers (down/up, volume kept)"
docker compose down
docker compose up -d --no-build --wait --wait-timeout 120
curl -fsS "$base/tasks" | grep -q "$marker"
echo "$(ts) ok   task retained after container replacement"

echo "$(ts) stopping db"
docker compose stop db
code=$(code_of /health)
echo "$(ts) GET /health during outage -> $code"
test "$code" = 503
code=$(code_of /tasks)
echo "$(ts) GET /tasks during outage -> $code"
test "$code" = 503

echo "$(ts) starting db"
docker compose start db
docker compose up -d --no-build --wait --wait-timeout 120
code=$(code_of /health)
echo "$(ts) GET /health after recovery -> $code"
test "$code" = 200
curl -fsS "$base/tasks" | grep -q "$marker"
echo "$(ts) ok   task retained after recovery"
echo 'Resilience checks passed'
