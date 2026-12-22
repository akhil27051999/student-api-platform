# student-api-platform

A small Student REST API (Flask + PostgreSQL), built as the workload for a hands-on platform project. Part A completes the [one2n SRE Bootcamp](https://one2n.io/sre-bootcamp) (exercises 1–11); Part B goes beyond it: CI supply-chain checks, Kubernetes hardening, SLOs, security policy, failure testing, backup/restore and cloud.

This is a **rebuild** of [v1](https://github.com/akhil27051999/sre-bootcamp-v1). v1's Flask app was imported in #3 and reworked to the Ex 1 spec; everything else is rebuilt phase by phase, and each phase must be backed by evidence.

> **Status:** Ex 1–9 complete (API, container, local setup, CI, production box, Kubernetes, Helm, Argo CD). Ex 10 (observability) and Ex 11 (dashboards and alerts) in review; Ex 11 still needs the Slack webhook and the API fault evidence. Next: Part B.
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

## Deploy to Kubernetes: Helm charts (Ex 8) via Argo CD (Ex 9)
Argo CD deploys the stack from this repo. Its only hand-applied piece is [argocd/bootstrap/](argocd/bootstrap/): an AppProject, the repository Secret, and the `root` Application. `root` renders [argocd/apps/](argocd/apps/), one Application per component, ordered by sync waves, all with auto-sync, prune and self-heal ([ADR-0007](docs/adr/0007-argocd-gitops-release-flow.md)).

The API has its own chart in [helm/student-api/](helm/student-api/). Vault, External Secrets and Postgres use community charts. Those are vendored in [helm/vendor/](helm/vendor/) as checksummed archives, unpacked next to them for Argo CD, with this repo's settings in [helm/values/](helm/values/).

DB credentials live in an in-cluster Vault. They reach the app and Postgres only through External Secrets Operator, which logs in with Vault's Kubernetes auth ([ADR-0005](docs/adr/0005-k8s-secrets-vault-eso.md)). Postgres runs on CloudNativePG ([ADR-0006](docs/adr/0006-helm-cnpg-local-path.md)).
```bash
make cluster-up         # Ex 6 cluster (also sets local-path as the default StorageClass)
make argocd-bootstrap   # verify vendored charts, install Argo CD, apply project/repo/root,
                        # set up Vault (first run: keys -> .vault/init.json), wait for all apps Healthy
make argocd-status      # applications (wave, sync, health, revision) + pods with their node
make argocd-ui          # UI on http://localhost:8443, prints the admin password
make postman-k8s        # Postman collection via a port-forward on localhost:8081
make k8s-port-forward   # API on http://localhost:8081 until Ctrl+C
```
| Wave | Application | Chart | Namespace | Node label |
|---|---|---|---|---|
| 0 | `vault` | `hashicorp/vault` 0.35.0 | `vault` | `type=dependent_services` |
| 1 | `external-secrets` | `external-secrets` 2.15.0 | `external-secrets` | `type=dependent_services` |
| 1 | `cnpg` | `cnpg/cloudnative-pg` 0.30.0 (operator) | `cnpg-system` | `type=dependent_services` |
| 2 | `student-api` | own chart (API ×2, init containers `wait-for-db` → `migrate`, Service, SecretStore, ExternalSecret) | `student-api` | `type=application` |
| 2 | `postgres` | `cnpg/cluster` 0.9.0 (Postgres 18, service `postgres-cluster-rw`) | `student-api` | `type=database` |
| | Argo CD itself | `argo/argo-cd` 10.20.12, installed by Helm in the bootstrap | `argocd` | `type=dependent_services` |

**Releasing.** Merge an app change to `main`, and CI builds and pushes `ghcr.io/…/student-api:sha-<commit>`. The `bump-image-tag` job then opens a PR setting `image.tag` in [helm/student-api/values.yaml](helm/student-api/values.yaml). The PR merges itself when `ci` passes, and Argo CD rolls the API within ~3 minutes. Don't edit the cluster by hand: Argo CD reverts drift. Change Git instead.

**Vault is sealed** after every Vault pod restart, and Argo CD shows `vault` as Progressing until you run `make vault-unseal` (or `make vault-setup`). **Keep `.vault/init.json` safe**: it's the only copy of the unseal key and root token, and it's git-ignored. To test a branch before merging, use `make argocd-bootstrap ARGOCD_REVISION=<branch>`; run it again without the variable afterwards. The plain Ex 7 manifests are preserved at tag [`ex07`](https://github.com/akhil27051999/student-api-platform/tree/ex07/k8s), and the Helm-only flow at tag [`ex08`](https://github.com/akhil27051999/student-api-platform/tree/ex08).

## Observability (one2n Ex 10)
Argo CD deploys the observability stack as four more Applications in the `observability` namespace, from the same app of apps. Prometheus, Grafana, Loki, kube-state-metrics, the Prometheus operator and the Blackbox exporter run on `type=dependent_services`. Two components run elsewhere: node-exporter runs on every node, and Alloy runs on `type=application`, next to the API pods. Why these tools, and how they're sized: [ADR-0008](docs/adr/0008-observability-stack.md).
```bash
make prometheus-ui      # Prometheus on http://localhost:9090 (/targets: everything should be UP)
make grafana-ui         # Grafana on http://localhost:3000, prints the admin login (from Vault via ESO)
```
| Wave | Application | Chart | What it runs |
|---|---|---|---|
| 1 | `prometheus-crds` | CRDs from `kube-prometheus-stack` 96.3.0 | ServiceMonitor, PodMonitor, Probe, PrometheusRule (CNPG's PodMonitor in wave 2 needs them) |
| 3 | `kube-prometheus-stack` | `prometheus-community/kube-prometheus-stack` 96.3.0 | Prometheus (2 days / 1.5 GB retention), Grafana, the operator, kube-state-metrics, node-exporter |
| 3 | `loki` | `grafana/loki` 7.7.0 | One single-binary pod, filesystem storage on a 2 Gi PVC, 72 h retention |
| 3 | `alloy` | `grafana/alloy` 1.17.0 | Log shipper (Promtail's successor): **only** the student-api pods' logs go to Loki |
| 3 | `blackbox-exporter` | `prometheus-community/prometheus-blackbox-exporter` 12.1.1 | HTTP probes of the API (`/healthcheck`), Argo CD (`/healthz`) and Vault (`/v1/sys/health`) |

**What gets scraped.**
- The API server.
- kubelet and cAdvisor on all three nodes.
- node-exporter on all three nodes.
- kube-state-metrics and CoreDNS.
- Prometheus, Grafana and the Prometheus operator.
- Postgres, through CloudNativePG's built-in exporter (`monitoring.enabled` in [helm/values/postgres.yaml](helm/values/postgres.yaml), scraped through a PodMonitor).
- The three Blackbox probes.

Minikube's controller-manager, scheduler, etcd and kube-proxy only listen on 127.0.0.1 inside the node, so those scrape jobs are off. Prometheus picks up every ServiceMonitor, PodMonitor, Probe and rule in the cluster, not only its own. For per-endpoint health, use `probe_success` (it has a `target` label); the three probes' `up` series have identical labels.

**Logs.** In Grafana, open Explore → Loki and query `{app="student-api"}`. Alloy only discovers pods with label `app.kubernetes.io/name=student-api` in namespace `student-api`, so Postgres, Vault, Argo CD and the stack's own logs never reach Loki. Minikube's runtime is Docker, so Alloy mounts `/var/lib/docker/containers` (the pod log files are symlinks into it) and parses Docker JSON.

**Grafana** has two data sources: Prometheus (the default) and Loki. Persistence is off, so anything changed in the UI is lost on restart; dashboards and data sources belong in Git. The admin login is generated once by `make vault-setup` at `secret/observability/grafana`, and ESO syncs it to the Secret `grafana-admin`. On a cluster bootstrapped before Ex 10, run `make vault-setup` once more to create it.

**Capacity.** Each node is a 3 GiB container, but the kubelet sees the whole Colima VM. `make cluster-up` therefore sets `kubelet system-reserved` so that each node advertises ~2.6 GiB. It restarts any kubelet that hasn't applied the setting. Requests are set to measured usage, so a pod that doesn't fit stays Pending instead of getting another pod OOM-killed. If you add anything to `dependent_services`, check `make kubectl ARGS="describe node student-api-m03"` first; ~65% of its memory is already requested.

Proof: [evidence/ex10/](docs/evidence/README.md#ex-10-observability-stack).

## Dashboards and alerts (one2n Ex 11)
Everything below is in [helm/observability-config/](helm/observability-config/), a small chart that Argo CD deploys at wave 4 (Application `observability-config`). Decisions: [ADR-0009](docs/adr/0009-alerting-rules-dashboards-slack.md).
```bash
make slack-webhook      # once: paste the Slack incoming-webhook URL (stored in Vault, never echoed)
make grafana-ui         # dashboards: folder "Student API Platform"
make alertmanager-ui    # Alertmanager on http://localhost:9093 (what fired, what was sent)
make rules-check        # promtool: rule syntax + unit tests (each alert fires on a fault, stays quiet without)
make dashboards         # regenerate the dashboard JSON from scripts/dashboards.py after editing it
```
**Dashboards**: Student API (requests, 5xx, p50–p99 latency with the alert lines), API error logs (Loki), Postgres (CloudNativePG), Nodes, Kubernetes, Endpoints (Blackbox). They're generated by [scripts/dashboards.py](scripts/dashboards.py) and loaded by Grafana's sidecar from labelled ConfigMaps. Edit the script, not Grafana: UI changes are lost on restart.

**Alerts** ([rules](helm/observability-config/templates/rules.yaml)). Thresholds and their reasons are in [values.yaml](helm/observability-config/values.yaml) and the [runbooks table](docs/runbooks/README.md). Each alert has a runbook:

| Alert | Fires when |
|---|---|
| `NodeCPUHigh` | VM CPU > 80% for 10m |
| `NodeDiskUsageHigh` | `/var` > 80% for 5m |
| `APIErrorRateHigh` | > 5% of requests are 5xx over 10m (at least 20 requests) |
| `APILatencyHigh` | p90 > 0.1 s, p95 > 0.25 s, p99 > 0.5 s, for 5m |
| `APIRequestRateHigh` | > 300 req/s for 5m (measured saturation ~570) |
| `PodRestarted` | A Postgres, Vault or Argo CD container started < 10 min ago |

The API alerts count user traffic only: `/metrics` and `/healthcheck` are excluded. The student-api chart's ServiceMonitor scrapes the API's `/metrics`. Each pod sums its gunicorn workers (`PROMETHEUS_MULTIPROC_DIR`, [gunicorn.conf.py](gunicorn.conf.py)) and labels routes `url_rule`; the filter also drops series with no `url_rule`. All three API alerts fired on real faults ([evidence 06](docs/evidence/ex11/06-fault-api.md)).

**Slack.** Alertmanager posts one message per alert and component. Each message has the value, threshold, severity, start and resolve times, runbook and dashboard, and resolved alerts are posted too. The webhook URL goes Vault → ESO → Secret `alertmanager-slack`, mounted as a file. `make vault-setup` seeds a placeholder, so a fresh cluster starts Healthy. Until `make slack-webhook` runs, Slack rejects every message (`alertmanager_notifications_failed_total` rises). A real fault, delivered to Slack: [evidence 07](docs/evidence/ex11/07-slack.md).

The chart's ~150 default alert rules are **off**: none has a runbook here, and several can't be right on Minikube.

Proof: [evidence/ex11/](docs/evidence/README.md#ex-11-dashboards-and-alerts).

## Documentation
- [docs/architecture.md](docs/architecture.md): what is deployed, request / delivery / secrets / observability paths, failure domains, known limitations
- [docs/operations.md](docs/operations.md): start/stop the lab, open the UIs (Argo CD, Grafana, Prometheus, Alertmanager), deploy, test a branch, unseal, rebuild
- [docs/components/](docs/components/README.md): one page per component: setup, how to verify, troubleshooting
- [docs/runbooks/](docs/runbooks/README.md): one page per alert, with the thresholds and their reasons
- [docs/adr/](docs/adr/README.md): architecture decisions
- [docs/evidence/](docs/evidence/README.md): proof for every exercise
- [docs/ROADMAP.md](docs/ROADMAP.md): phases, required proof for each, status
- [docs/STRUCTURE.md](docs/STRUCTURE.md): how the docs are organized

## Author
Akhil Thyadi