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

| Method | Path     | Result                                   |
|--------|----------|------------------------------------------|
| GET    | /health  | 200 `{"status":"ok"}` or 503             |
| GET    | /tasks   | 200, JSON array                          |
| POST   | /tasks   | 201 for valid `{"title": ...}`, else 400 |

## Cleanup

```bash
docker compose down        # keeps data
# docker compose down -v   # deletes the volume — only after grading
```
