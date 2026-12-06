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

## Run in Docker
The image is a multi-stage build on `python:3.14-alpine`. It runs gunicorn as non-root UID 10001 and contains only runtime dependencies (no pytest, no pip in the app venv).

```bash
make docker-run      # builds student-api:1.0.0, starts Postgres, runs migrations from the image, starts the API on :5001
make docker-stop     # removes the API container
```

| Step | What happens |
|---|---|
| `docker-build` | `docker build -t student-api:$(VERSION) .`, a semver tag set once in the Makefile; `latest` is never used |
| `docker-migrate` | Runs `flask db upgrade` in a throwaway container from the same image |
| `docker-run` | Starts the API on network `student-network`, so it reaches Postgres by container name |

Config is injected at runtime with `--env-file .env`; nothing is baked into the image. `POSTGRES_HOST` is overridden to the Postgres container name, because `localhost` inside a container is the container itself.

`make run` (local) and `make docker-run` both use port 5001, so stop one before starting the other.

## Documentation
- [docs/ROADMAP.md](docs/ROADMAP.md): phases, required proof for each, status
- [docs/STRUCTURE.md](docs/STRUCTURE.md): how the docs are organized
- [docs/adr/](docs/adr/): architecture decisions
- [docs/runbooks/](docs/runbooks/): one page per alert

## Author
Akhil Thyadi