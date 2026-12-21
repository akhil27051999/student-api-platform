# Student API (Flask app, image, Helm chart)

The workload: a Flask REST API for students, backed by Postgres. Routes and status codes: [openapi.yaml](../../openapi.yaml).

## How it's set up here

**App code**
| File | What it does |
|---|---|
| [app/__init__.py](../../app/__init__.py) | App factory `create_app()`. Registers `/api/v1/students`, `/healthcheck`, JSON 404/405 handlers. Calls `PrometheusMetrics(app)`, which serves `/metrics`. |
| [app/config.py](../../app/config.py) | All settings come from environment variables (`POSTGRES_*`, `DEBUG`). The DB URL is built with `URL.create` (a password with `@` broke an f-string URL, commit `0c2d686`). `pool_pre_ping: True` (see Troubleshooting). |
| [app/logger.py](../../app/logger.py) | Logs go to stdout. Level from `LOG_LEVEL` (default `INFO`). Format: `<time> <LEVEL> <logger> <message>`. Health and home routes log at `DEBUG` to keep probe noise out. |
| [app/wsgi.py](../../app/wsgi.py) | `app = create_app()` for gunicorn. |

**Image** ([Dockerfile](../../Dockerfile), [ADR-0001](../adr/0001-alpine-base-image.md))
- Two stages on `python:3.14-alpine`. The build stage makes a venv with runtime deps only, then removes pip.
- The runtime stage runs as uid/gid `10001`. It holds only `app/` and `migrations/` (`.dockerignore` is an allowlist).
- Command: `gunicorn --bind 0.0.0.0:5000 --workers 2 --access-logfile - --no-control-socket app.wsgi:app`. The access log goes to stdout.
- Metrics: **single-process mode**. There is no `gunicorn.conf.py` and no `PROMETHEUS_MULTIPROC_DIR` on this branch. Each of the 2 workers keeps its own counters (see Troubleshooting).

**Helm chart** [helm/student-api/](../../helm/student-api/) ([ADR-0006](../adr/0006-helm-cnpg-local-path.md)). Argo CD deploys it as Application `student-api`, wave 2.
| Template | Key settings |
|---|---|
| `deployment.yaml` | 2 replicas, `nodeSelector: type=application`. Pod runs as non-root `10001`. Every container: `allowPrivilegeEscalation: false`, drop `ALL`. `automountServiceAccountToken: false`. Readiness and liveness probes on `/healthcheck`. Requests 100m CPU / 128Mi; memory limit 256Mi. A `checksum/config` annotation rolls the pods when the ConfigMap changes. |
| init container 1: `wait-for-db` | `postgres:18-alpine` loops on `pg_isready` until `postgres-cluster-rw:5432` answers. |
| init container 2: `migrate` | Same API image, runs `flask --app app db upgrade`. A no-op once the schema is at head. |
| `configmap.yaml` | `student-api-config`: `DEBUG`, `LOG_LEVEL`, `POSTGRES_HOST`, `POSTGRES_PORT`. |
| `secrets.yaml` | ServiceAccount `student-api-secrets`, SecretStore `vault`, ExternalSecret `student-api-db`. See [secrets-vault-eso.md](secrets-vault-eso.md). |
| `service.yaml` | ClusterIP Service `student-api`, port 80 → 5000. No Ingress. |
| `servicemonitor.yaml` | Prometheus scrapes `/metrics` on every pod every 30s (job `student-api`). |

**Image tag:** `image.tag: sha-633722d` in [values.yaml](../../helm/student-api/values.yaml). It is an immutable `sha-<commit>` tag, never `1.0.0`. CI changes it through a PR ([ci-release.md](ci-release.md)).

**Config at runtime:** the API and the `migrate` init container read the ConfigMap plus Secret `student-api-db` (`POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`) through `envFrom`. Nothing is baked into the image.

## How to verify it works

1. Pods are Running on the `application` node, with both init containers done ([evidence/ex07/01](../evidence/ex07/01-placement.md); the Helm chart kept the same init containers):
   ```bash
   make kubectl ARGS="-n student-api get pods -o wide"
   ```
   ```text
   NAME                          READY   STATUS    RESTARTS   AGE     IP              NODE
   student-api-cc5cbb785-6gqds   1/1     Running   0          6m48s   10.244.64.138   student-api
   student-api-cc5cbb785-rx7ph   1/1     Running   0          6m48s   10.244.64.137   student-api
   ```
   (from [evidence/ex08/01](../evidence/ex08/01-helm-releases.md))

2. The first deploy's `migrate` log applies the schema; later pods find it at head:
   ```bash
   make kubectl ARGS="-n student-api logs <pod> -c migrate"
   ```
   ```text
   INFO  [alembic.runtime.migration] Running upgrade  -> a1db38248460, create students table
   ```

3. The whole API answers through the Service (port-forward on `localhost:8081`):
   ```bash
   make postman-k8s
   ```
   ```text
   │                requests │                 9 │                 0 │
   │              assertions │                12 │                 0 │
   ```
   (from [evidence/ex09/02](../evidence/ex09/02-release-flow.md)). For manual calls: `make k8s-port-forward`, then `curl -i localhost:8081/healthcheck` → `200` with `{"status":"ok"}` ([evidence/ex01/03](../evidence/ex01/03-healthcheck.md)).

4. Logs reach Loki. In Grafana Explore, query `{app="student-api"} != "kube-probe"`. You see the access log and the app's own lines ([evidence/ex10/02](../evidence/ex10/02-loki.md)):
   ```text
   2026-12-21 20:01:27,418 INFO app student created id=9
   127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "POST /api/v1/students HTTP/1.1" 201 49 "-" "PostmanRuntime/7.39.1"
   2026-12-21 20:01:27,461 WARNING app create rejected: duplicate email
   ```

5. Unit tests (SQLite, local venv): `make test` → `13 passed` ([evidence/ex01/01](../evidence/ex01/01-tests.md)).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| One `500` per pooled connection right after Postgres restarts. Log: `psycopg.errors.AdminShutdown: terminating connection due to administrator command` | SQLAlchemy reused connections that the restart had killed. | `pool_pre_ping: True` in `app/config.py` (PR #15, image `sha-24e61c8`). After the fix: 0 `AdminShutdown` ([evidence/ex07/03](../evidence/ex07/03-postman.md)). |
| Successive scrapes of one pod's `/metrics` return `218, 218, 119, 119…`; `rate()` on API metrics is noise | Each of the 2 gunicorn workers keeps its own counters. A scrape sees whichever worker answered. | **Open.** Fix is PR #22 on branch `fix/api-metrics-multiprocess` (multiprocess mode, `gunicorn.conf.py`). Not merged, not deployed ([ADR-0009](../adr/0009-alerting-rules-dashboards-slack.md)). |
| `pg_isready` in `wait-for-db` needs a user name | uid 10001 has no passwd entry in the image. | `-U healthcheck` is passed (comment in `deployment.yaml`). |
| `make postman-k8s` hits only one pod | `kubectl port-forward` to a Service picks a single pod. | Expected. Blackbox probes reach both pods ([evidence/ex10/02](../evidence/ex10/02-loki.md)). |

## Known gaps

| Gap | Closed by |
|---|---|
| `/metrics` is per worker. The API alerts' filter `url_rule!~"/metrics\|/healthcheck"` needs the `url_rule` label, but this image labels requests by `path` (the exporter's default). Both are fixed by #22. | [Roadmap Ex 11](../ROADMAP.md#ex-11-dashboards-and-alerts) (open item) |
| One `/healthcheck` for liveness and readiness. It doesn't check the DB. | [B2](../ROADMAP.md#b2-kubernetes-hardening) (`/healthz` + `/readyz`) |
| Plain-text logs, no request ID. | [B2](../ROADMAP.md#b2-kubernetes-hardening) |
| No HPA, PDB, NetworkPolicy, Ingress or `readOnlyRootFilesystem`. | [B2](../ROADMAP.md#b2-kubernetes-hardening) |
| Each replica runs migrations in its init container. A first-time migration on two replicas can race (comment in `deployment.yaml`). | [B3](../ROADMAP.md#b3-gitops-advanced) (PreSync Job) |
| API returns `500`, not `503` or a retry, while the DB is briefly unreachable after a restart ([evidence/ex07/03](../evidence/ex07/03-postman.md)). | [B6](../ROADMAP.md#b6-break-it-most-valuable-phase) |
| Unit tests run on SQLite, not Postgres. | [B1](../ROADMAP.md#b1-ci-supply-chain) |
| `app/config.py` still has default credentials (`user` / `password`) if the env vars are missing ([ADR-0006](../adr/0006-helm-cnpg-local-path.md) follow-up). | No roadmap item yet |
| A new DB password in the Secret reaches the pods only after a restart (`envFrom` is read at container start). | No roadmap item yet |
