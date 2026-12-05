#!/usr/bin/env bash
# Seeds a database with the v1 schema (no status column) before the new API
# starts, so the CI run proves the migration keeps existing tasks.
# Usage: bash migration-test.sh seed   (before compose up)
#        bash migration-test.sh verify (after compose up)
set -euo pipefail
base=${BASE_URL:-http://localhost:8080}
case "${1:-}" in
  seed)
    docker compose up -d --wait --wait-timeout 60 db
    docker compose exec -T db sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "
      CREATE TABLE tasks (id SERIAL PRIMARY KEY, title TEXT NOT NULL);
      INSERT INTO tasks(title) VALUES ('"'"'legacy-v1-task'"'"');"'
    echo 'Seeded v1 schema with legacy-v1-task'
    ;;
  verify)
    curl -fsS "$base/tasks?status=pending" | grep -q '"legacy-v1-task"'
    docker compose exec -T db sh -c 'psql -At -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT version FROM schema_migrations ORDER BY version"'
    echo 'Migration preserved legacy task with default status pending'
    ;;
  *) echo "usage: $0 seed|verify" >&2; exit 2 ;;
esac
