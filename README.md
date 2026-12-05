# DevOps Task Service

Multi-tier lab stack: Nginx reverse proxy → Flask REST API (gunicorn) → PostgreSQL with a named volume.

```
Browser / curl → 127.0.0.1:8080 → Nginx (proxy)
                                   ↓
                              Flask API :8000 (api)
                                   ↓
                              PostgreSQL :5432 (db)
                                   ↓
                              named volume dbdata
```

Only `proxy` publishes a host port (bound to `127.0.0.1`). `api` and `db` talk over the Compose network.

## Run locally

```bash
cp .env.example .env          # then set a unique local password
docker compose config --quiet
docker compose up -d --build --wait --wait-timeout 120
docker compose ps
bash smoke.sh
```

## API

| Method | Path                 | Result                                                        |
|--------|----------------------|---------------------------------------------------------------|
| GET    | /health              | 200 `{"status":"ok"}` (also runs migrations) or 503           |
| GET    | /tasks               | 200, JSON array of `{id,title,status}`                        |
| GET    | /tasks?status=done   | 200 filtered list; 400 for a status other than pending/done   |
| POST   | /tasks               | 201 for valid `{"title": ...}` (status `pending`), else 400   |
| PATCH  | /tasks/<id>          | 200 for `{"status":"pending"\|"done"}`, 400 invalid, 404 missing |
| GET    | /metrics             | 200 `{"total":N,"by_status":{"pending":N,"done":N}}`          |

Any endpoint returns 503 while the database is unreachable.

## Tests

* `smoke.sh` — creation, retrieval, update, filtering, invalid title/status, missing ID, metrics.
* `migration-test.sh seed|verify` — seeds a v1 schema (no `status`) before the API starts, then checks the legacy row survived with status `pending`.
* `resilience.sh` — task survives `docker compose down`/`up`; `/health` and `/tasks` return 503 while `db` is stopped and recover to 200.

All three run in GitHub Actions (`.github/workflows/ci.yml`) as separate jobs:

```
lint → build ─┬→ smoke ──────┐
              ├→ migration ──┼→ deliver (push to main only)
              └→ resilience ─┘
```

`build` builds `task-api:<commit-sha>` once and passes it to the test jobs as an artifact (`docker save` / `docker load`), so every test runs against the same image. `deliver` publishes that tested image as artifact `task-api-<commit-sha>` and pushes it to Docker Hub as `<user>/task-api:<commit-sha>` and `<user>/task-api:latest`.

### Docker Hub secrets

The push needs two repository secrets (GitHub → Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `DOCKERHUB_USERNAME` | Docker Hub username |
| `DOCKERHUB_TOKEN` | Docker Hub personal access token with Read & Write scope (not the account password) |

Without them `deliver` still uploads the artifact and only shows a warning that the push was skipped. Pull requests never get the secrets, and the push runs only for `main`.

## Schema migrations

`app.py` keeps an append-only `MIGRATIONS` list recorded in `schema_migrations`:

1. create `tasks(id, title)` (the v1 schema),
2. add `status TEXT NOT NULL DEFAULT 'pending'`,
3. add `CHECK (status IN ('pending','done'))`.

The change is additive, so existing rows get `pending` and the v1 image still works against the migrated database (it never names `status`, and inserts get the default). Rolling the image back to v1 therefore does not need a schema rollback; the extra column simply stays.

## Cleanup

```bash
docker compose down        # keeps data
# docker compose down -v   # deletes the volume — only after grading
```
