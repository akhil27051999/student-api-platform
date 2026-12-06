# student-api-platform

A small Student REST API (Flask + PostgreSQL), built as the workload for a hands-on platform project. Part A completes the [one2n SRE Bootcamp](https://one2n.io/sre-bootcamp) (exercises 1–11); Part B goes beyond it: CI supply-chain checks, Kubernetes hardening, SLOs, security policy, failure testing, backup/restore and cloud.

This is a **rebuild** of [v1](https://github.com/akhil27051999/sre-bootcamp-v1). v1's Flask app was imported in #3 and reworked to the Ex 1 spec; everything else is rebuilt phase by phase, and each phase must be backed by evidence.

> **Status:** Ex 1 (REST API) complete. Next: Ex 2 (containerise).
> Plan and progress: [docs/ROADMAP.md](docs/ROADMAP.md) · Evidence: [docs/evidence/](docs/evidence/README.md)

## API
Base path `/api/v1`. Full contract: [openapi.yaml](openapi.yaml). Postman collection: [postman/](postman/).

| Method | Path | Success | Errors |
|---|---|---|---|
| GET | `/healthcheck` | 200 | – |
| GET | `/api/v1/students` | 200 | – |
| POST | `/api/v1/students` | 201 | 400 invalid input, 409 duplicate email |
| GET | `/api/v1/students/{id}` | 200 | 404 |
| PUT | `/api/v1/students/{id}` | 200 | 400, 404, 409 |
| DELETE | `/api/v1/students/{id}` | 200 | 404 |

All errors are JSON: `{"error": "...", "details": [...]}`.

## Local setup
**Prerequisites:** Python 3, Docker, `make`.

```bash
cp .env.example .env      # then set POSTGRES_PASSWORD
make run                  # venv + deps, Postgres container, migrations, API on http://localhost:5001
make test                 # unit tests
make help                 # all targets
```

| Variable | Purpose | Default in `.env.example` |
|---|---|---|
| `POSTGRES_USER` / `POSTGRES_PASSWORD` / `POSTGRES_DB` | DB credentials; also used to initialise the container | `student_user` / `change-me` / `student_postgres_db` |
| `POSTGRES_HOST` / `POSTGRES_PORT` | Where the app connects | `localhost` / `5432` |
| `LOG_LEVEL` | Log level (logs go to stdout) | `INFO` |
| `DEBUG` | Flask debug mode | `False` |

**Gotchas on macOS**
- Port **5000** is held by AirPlay Receiver, so the API runs on **5001**.
- A local Homebrew Postgres on 5432 takes precedence over the container: `brew services stop postgresql@18`.
- `POSTGRES_*` values only apply when the container is first created. After changing them, run `make db-down` (deletes data), then `make run`.

## Documentation
- [docs/ROADMAP.md](docs/ROADMAP.md): phases, required proof for each, status
- [docs/STRUCTURE.md](docs/STRUCTURE.md): how the docs are organized
- [docs/adr/](docs/adr/): architecture decisions
- [docs/runbooks/](docs/runbooks/): one page per alert

## Author
Akhil Thyadi