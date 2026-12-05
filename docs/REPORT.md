# Laboratory Work No. 2 — Multi-Tier Application Deployment and CI/CD Automation

> Draft. Fields marked `TODO` need local evidence (screenshots, status codes, timestamps)
> from running the stack with Docker Desktop. Export to PDF/DOCX for submission.
> Do not paste passwords, tokens or personal data.

- Repository: https://github.com/Yeroxachi/devops_lab_cicd
- Final commit SHA on `main`: `TODO`
- Successful workflow run: `TODO (link)`
- Failed workflow run: `TODO (link)`

## 1. Architecture

```
Browser / curl ──► 127.0.0.1:8080 ──► proxy (nginx:alpine)
                                         │  proxy_pass http://api:8000
                                         ▼
                                     api (task-api:<tag>, gunicorn, non-root)
                                         │  psycopg → host "db"
                                         ▼
                                     db (postgres:16-alpine)
                                         │
                                         ▼
                                     named volume dbdata
```

Only `proxy` publishes a host port, bound to loopback. `api` and `db` are reachable only on the
Compose network by service name. Start-up order is enforced with health checks:
`db` (`pg_isready`) → `api` (`GET /health`) → `proxy`.

Configuration is separated from code: credentials come from `.env` (git-ignored, copied from
`.env.example`); the image tag comes from `IMAGE_TAG`.

## 2. Environment and Git evidence

TODO: output of `wsl -l -v`, `docker version`, `docker compose version`, `git --version`,
`git check-ignore .env`.

Branches:

| Branch | Purpose |
|---|---|
| `main` | Baseline service, then merged CI and the final assignment |
| `feature/ci` | GitHub Actions workflow (PR into `main`) |
| `ci/failure-demo` | Controlled CI failure: invalid-title expectation 400 → 422 (red), then restored (green). Not merged |
| `feature/project-tracking` | Final independent assignment |
| `feature/version-two` | Harmless response change for the rollback exercise (local only) |

## 3. Commands

```bash
cp .env.example .env
docker compose config --quiet
docker compose up -d --build --wait --wait-timeout 120
docker compose ps
bash smoke.sh
```

## 4. Evidence log

| Check | Expected | Actual / evidence |
|---|---|---|
| Health | 200 | TODO |
| Valid POST | 201 | TODO (task id = …) |
| Invalid POST | 400 | TODO |
| Persistence | Task retained | TODO (also automated: `resilience.sh` in CI) |
| DB outage / recovery | 503 / 200 | TODO timestamps (also automated in CI) |
| CI failure / fix | Red / green | `ci/failure-demo` runs: TODO links |
| Rollback | v1 restored | TODO `docker compose images` output |

## 5. Final assignment — project tracking

### 5.1 Status field and migration
`app.py` holds an append-only `MIGRATIONS` list; applied versions are stored in
`schema_migrations`, and a transaction-scoped advisory lock serialises concurrent workers.

1. `CREATE TABLE IF NOT EXISTS tasks (id SERIAL PRIMARY KEY, title TEXT NOT NULL)` — the v1 schema.
2. `ALTER TABLE tasks ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'pending'`.
3. `ALTER TABLE tasks ADD CONSTRAINT tasks_status_check CHECK (status IN ('pending','done'))`.

Existing rows receive `pending`. CI proves this: `migration-test.sh seed` creates the v1 table
with a `legacy-v1-task` row before the new API starts, and `migration-test.sh verify` checks
that the row is returned by `GET /tasks?status=pending`.

### 5.2 Endpoints

| Request | Result |
|---|---|
| `PATCH /tasks/<id>` `{"status":"done"}` | 200 with the updated task |
| `PATCH` with a status other than pending/done, or none | 400 |
| `PATCH /tasks/<missing id>` | 404 |
| `GET /tasks?status=pending\|done` | filtered list, parameterised `WHERE status = %s` |
| `GET /tasks?status=other` | 400 |
| `GET /metrics` | `{"total":N,"by_status":{"pending":N,"done":N}}` |
| any endpoint while DB is down | 503 |

### 5.3 Automated tests (all run in GitHub Actions)
- `smoke.sh`: health, creation, retrieval, invalid title, filtering before and after update,
  update, invalid status (body and query), missing ID, metrics.
- `resilience.sh`: task survives `docker compose down` / `up`; `/health` and `/tasks` return 503
  while `db` is stopped and `/health` returns 200 after `start db`; timestamps are printed in the log.
- Pipeline jobs: `lint` (py_compile, shellcheck, `docker compose config`) → `build` (image
  `task-api:<commit-sha>`, passed on via `docker save`/`load`) → `smoke`, `migration`,
  `resilience` in parallel → `deliver`. A failure is visible per stage in the workflow graph.
- Push to `main` exports the tested image as artifact `task-api-<commit-sha>` (job `deliver`)
  and pushes the same image to Docker Hub as `<user>/task-api:<commit-sha>` and `:latest`.
  Credentials are the repository secrets `DOCKERHUB_USERNAME` / `DOCKERHUB_TOKEN` (an access
  token, not the password); they are never available to pull-request runs. TODO: Docker Hub link.

### 5.4 Pull request and CI
The first push of `feature/project-tracking` deliberately expected 400 for a missing ID; the run
failed at *Integration tests*. The fix (expect 404) produced a green run, and the PR was merged
only after that. TODO: links and screenshots.

### 5.5 Rollback and backward compatibility
```bash
git switch main && git pull --ff-only
IMAGE_TAG=v1 docker compose build api
IMAGE_TAG=v1 docker compose up -d --no-build --wait
git switch -c feature/version-two     # harmless response change
IMAGE_TAG=v2 docker compose build api
IMAGE_TAG=v2 docker compose up -d --no-build --wait
IMAGE_TAG=v1 docker compose up -d --no-build --wait   # rollback, no rebuild
docker compose images
```
TODO: responses after each deployment.

The migration is additive (new column with a default, plus a constraint). An older image that
never mentions `status` keeps working against the migrated schema: its `SELECT id, title` ignores
the column and its `INSERT INTO tasks(title)` gets the default. So an image rollback is safe
without a schema rollback; the column simply stays. A destructive change (dropping or renaming a
column) would break older images and would need an expand/contract sequence instead.

### 5.6 Optional challenge — metrics
`GET /metrics` is read-only and is covered by `smoke.sh`. It is not a monitoring system: it is a
point-in-time snapshot with no history, alerting, latency/error rates, resource metrics or logs,
and it is unavailable exactly when the database is down. A real setup would scrape metrics into a
time-series store (e.g. Prometheus) with dashboards and alerts.

## 6. Reflection
TODO: describe one failure you hit (e.g. the intentional CI failures above: the evidence was the
`FAIL: PATCH missing id — expected 400, got 404` line in the *Integration tests* step; the fix was
correcting the expectation).

Before production this service would additionally need: authentication and authorisation,
TLS termination at the proxy, secret management instead of `.env` files, automated backups and
restore tests for the volume, dependency and image vulnerability scanning, a proper migration tool,
monitoring/alerting and centralised logs, and restart policies / orchestration for continuous recovery.

## 7. Control questions
1. **Image vs container** — an image is a packaged template; a container is its running or stopped instance.
2. **Why Compose** — it defines and manages related services declaratively.
3. **Why a volume** — data persists independently of the container lifecycle.
4. **Why a reverse proxy** — one entry point that routes requests and hides internal services.
5. **Why health checks** — they signal readiness and coordinate start-up order.
6. **CI vs CD** — CI validates changes; delivery prepares a tested, versioned release.
7. **Why commit-based tags** — they link an artifact to the exact source revision.
8. **Why keep `.env` out of Git** — to avoid leaking credentials.
9. **Why `set -euo pipefail`** — the script stops on any failing command (`-e`), on unset variables
   (`-u`), and when any stage of a pipeline fails, not just the last one (`pipefail`), so a failed
   `curl` piped into `grep` cannot be hidden.

## 8. Conclusion
TODO.
