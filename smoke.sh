#!/usr/bin/env bash
set -euo pipefail
base=http://localhost:8080
curl -fsS "$base/health" | grep -q '"ok"'
marker="ci-task-$(date +%s)"
status=$(curl -sS -o /tmp/lab-task.json -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -d "{\"title\":\"$marker\"}" "$base/tasks")
test "$status" = 201
curl -fsS "$base/tasks" | grep -q "$marker"
status=$(curl -sS -o /dev/null -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -d '{"title":""}' "$base/tasks")
test "$status" = 422
echo 'All smoke tests passed'
