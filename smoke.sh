#!/usr/bin/env bash
set -euo pipefail
base=${BASE_URL:-http://localhost:8080}

# req METHOD PATH [JSON] -> sets $code and $body
req() {
  local args=(-sS -o /tmp/lab-body.json -w '%{http_code}' -X "$1")
  if [ $# -ge 3 ]; then
    args+=(-H 'Content-Type: application/json' -d "$3")
  fi
  code=$(curl "${args[@]}" "$base$2")
  body=$(cat /tmp/lab-body.json)
}

expect() {
  if [ "$code" != "$1" ]; then
    echo "FAIL: $2 — expected $1, got $code: $body" >&2
    # Surfaces the failure as an annotation in the GitHub Actions run summary.
    [ -n "${GITHUB_ACTIONS:-}" ] && echo "::error title=Smoke test failed::$2 — expected $1, got $code"
    exit 1
  fi
  echo "ok   $2 ($code)"
}

contains() { grep -q -- "$1" <<<"$body"; }

# Health
req GET /health
expect 200 "GET /health"
contains '"ok"'

# Create
marker="ci-task-$(date +%s)-$RANDOM"
req POST /tasks "{\"title\":\"$marker\"}"
expect 201 "POST /tasks valid"
contains '"pending"'
id=$(sed -n 's/.*"id": *\([0-9][0-9]*\).*/\1/p' <<<"$body")
test -n "$id"

# Retrieve
req GET /tasks
expect 200 "GET /tasks"
contains "$marker"

# Invalid title
req POST /tasks '{"title":""}'
expect 400 "POST /tasks empty title"

# Filtering before update: task is pending, not done
req GET "/tasks?status=pending"
expect 200 "GET /tasks?status=pending"
contains "$marker"
req GET "/tasks?status=done"
expect 200 "GET /tasks?status=done"
! contains "$marker" || { echo "FAIL: pending task listed as done" >&2; exit 1; }

# Update status
req PATCH "/tasks/$id" '{"status":"done"}'
expect 200 "PATCH /tasks/$id status=done"
contains '"done"'

# Filtering after update
req GET "/tasks?status=done"
expect 200 "GET /tasks?status=done after update"
contains "$marker"
req GET "/tasks?status=pending"
! contains "$marker" || { echo "FAIL: done task listed as pending" >&2; exit 1; }

# Invalid status (update and filter)
req PATCH "/tasks/$id" '{"status":"archived"}'
expect 400 "PATCH invalid status"
req PATCH "/tasks/$id" '{}'
expect 400 "PATCH missing status"
req GET "/tasks?status=archived"
expect 400 "GET /tasks?status=archived"

# Missing ID
req PATCH /tasks/999999999 '{"status":"done"}'
expect 404 "PATCH missing id"

# Metrics
req GET /metrics
expect 200 "GET /metrics"
contains '"by_status"'
contains '"done"'
contains '"pending"'
contains '"total"'

echo 'All smoke tests passed'
