# student-api-platform

A small Student REST API (Flask + PostgreSQL), built as the workload for a hands-on platform project. Part A completes the [one2n SRE Bootcamp](https://one2n.io/sre-bootcamp) (exercises 1–11); Part B goes beyond it: CI supply-chain checks, Kubernetes hardening, SLOs, security policy, failure testing, backup/restore and cloud.

This is a **rebuild** of [v1](https://github.com/akhil27051999/sre-bootcamp-v1). v1's Flask app was imported in #3 and reworked to the Ex 1 spec; everything else is rebuilt phase by phase, and each phase must be backed by evidence.

> **Status:** Ex 1–3 complete (REST API, container, one-click local setup). Next: Ex 4 (CI).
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

## Quick start
```bash
./scripts/install-prereqs.sh   # once: git, make, curl, docker + compose (macOS or Ubuntu); skips what's installed
make run                       # DB -> migrations -> image -> API on http://localhost:5001
```
On a fresh clone, `make run` creates `.env` from `.env.example`. Change `POSTGRES_PASSWORD` in `.env` if the machine is shared.

## How `make run` works
The stack is defined in [docker-compose.yaml](docker-compose.yaml): `db` (Postgres 18 with a healthcheck), `migrate` (a one-shot `flask db upgrade`) and `api` (gunicorn, non-root, built from the [Dockerfile](Dockerfile)).

| Order | Target | What it does | Safe to re-run? |
|---|---|---|---|
| 1 | `make db-start` | Starts `db` and waits until its healthcheck passes | Yes: no-op if already healthy |
| 2 | `make build` | Builds `student-api:1.0.0` (semver, never `latest`) | Yes: cached layers |
| 3 | `make db-migrate` | Runs migrations in a throwaway container | Yes: no-op if already at head |
| 4 | `make run` | Runs 1–3, starts `api`, waits for `/healthcheck` | Yes |

Each target runs the ones before it, so `make run` on its own is enough. The other targets:

| Target | Effect |
|---|---|
| `make ps` / `make logs` | Stack status / follow API logs |
| `make stop` | Stop containers, **keep** data |
| `make down` | Remove containers **and the DB volume** |
| `make test` | Unit tests in a local venv (Python 3 needed) |
| `make help` | List all targets |

**Configuration** comes from `.env` at runtime; nothing is baked into the image. Compose sets `POSTGRES_HOST=db` for the containers, because `localhost` inside a container is the container itself. The DB port is not published to the host; use `docker compose exec db psql -U student_user student_postgres_db` to reach it.

| Variable | Purpose | Default in `.env.example` |
|---|---|---|
| `POSTGRES_USER` / `POSTGRES_PASSWORD` / `POSTGRES_DB` | DB credentials; also initialise the DB on first start | `student_user` / `change-me` / `student_postgres_db` |
| `LOG_LEVEL` | Log level (logs go to stdout) | `INFO` |
| `DEBUG` | Flask debug mode | `False` |

**Gotchas**
- The API is on port **5001**, because macOS AirPlay Receiver holds 5000. It's bound to `127.0.0.1` only.
- `POSTGRES_*` values only apply when the DB volume is first created. After changing them, `make down` (deletes data), then `make run`.
- "Wrong thing answering on a port": `lsof -nP -iTCP:<port> -sTCP:LISTEN`. A process bound to `127.0.0.1` wins over one bound to `*`.

## Production box (one2n Ex 5)
A UTM VM on the Mac treated as production: [vagrant/Vagrantfile](vagrant/Vagrantfile) creates it, [vagrant/provision.sh](vagrant/provision.sh) installs Docker, and [deploy/docker-compose.prod.yaml](deploy/docker-compose.prod.yaml) runs Postgres → migrations → **2 API containers** → **Nginx** ([config](deploy/nginx/nginx.conf)) on port **8080**.

Needs UTM, Vagrant and `vagrant plugin install vagrant_utm` (Apple Silicon).
```bash
make vm-up            # create + provision the box (first run downloads the box)
make vm-ssh           # once: create /etc/student-api/prod.env from deploy/.env.prod.example
                      #   sudo install -m 0640 -o root -g docker /dev/stdin /etc/student-api/prod.env
make deploy           # pull the GHCR image, migrate, start the stack
make postman-prod     # Postman collection against http://127.0.0.1:8080
```
On the box (`make vm-ssh`, `cd /srv/student-api`): `make prod-ps`, `make prod-logs` (Nginx log shows which API served each request), `make prod-stop`, `make prod-down` (deletes the DB volume). Why the image is pulled and where the secrets live: [ADR-0003](docs/adr/0003-production-box-deploy.md).

## Kubernetes cluster (one2n Ex 6)
A 3-node Minikube cluster (Docker driver, Calico CNI) with nodes labelled `type=application`, `type=database`, `type=dependent_services`. Needs Minikube, kubectl and Colima with at least 6 CPU / 10 GiB (`colima start --cpu 6 --memory 10`); halt the Ex 5 box first (`make vm-halt`).
```bash
make cluster-up                         # create or start, wait for Ready, apply labels
make cluster-status                     # nodes + type label
make kubectl ARGS="get pods -A"         # kubectl against this cluster only
make cluster-stop / make cluster-delete
```
The cluster uses a **project-local kubeconfig** (`.kube/config`, git-ignored), so it never touches `~/.kube/config` or its current context. Plain `kubectl` in your shell still points wherever it pointed before; use `make kubectl` or `export KUBECONFIG=$PWD/.kube/config`. Why: [ADR-0004](docs/adr/0004-minikube-docker-driver-calico.md).

## Deploy to Kubernetes (one2n Ex 7)
Plain manifests in [k8s/](k8s/), one per component: `namespaces`, `vault`, `external-secrets` (rendered from the pinned chart), `secrets` (SecretStore + ExternalSecret), `database`, `application`. DB credentials live in an in-cluster Vault and reach the app only through External Secrets Operator using Vault's Kubernetes auth ([ADR-0005](docs/adr/0005-k8s-secrets-vault-eso.md)).
```bash
make cluster-up       # Ex 6 cluster
make k8s-deploy       # everything, in order; first run also initialises Vault (keys -> .vault/init.json)
make k8s-status       # pods + nodes, ESO sync state
make postman-k8s      # Postman collection via a port-forward on localhost:8081
make k8s-port-forward # API on http://localhost:8081 until Ctrl+C
```
| Placement | Node label |
|---|---|
| API (2 replicas, init containers `wait-for-db` → `migrate`), Postgres | `type=application`, `type=database` |
| Vault, ESO | `type=dependent_services` |

**After a Vault pod restart** Vault is sealed: run `make vault-unseal`. **Keep `.vault/init.json` safe**: it's the only copy of the unseal key and root token, and it's git-ignored. `make k8s-deploy` is safe to re-run; it never rotates the DB password.

## Documentation
- [docs/ROADMAP.md](docs/ROADMAP.md): phases, required proof for each, status
- [docs/STRUCTURE.md](docs/STRUCTURE.md): how the docs are organized
- [docs/adr/](docs/adr/): architecture decisions
- [docs/runbooks/](docs/runbooks/): one page per alert

## Author
Akhil Thyadi