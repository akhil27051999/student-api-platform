# Architecture

What is deployed **today** (end of one2n Part A, Ex 1–11). Plans are in [ROADMAP.md](ROADMAP.md).

## Context
A Student REST API (Flask + PostgreSQL), used as the workload for a hands-on platform. Everything runs on one Mac:
- **Kubernetes:** a 3-node Minikube cluster. Each node is a Docker container inside the Colima VM (6 vCPU, 10 GiB, ADR-0004).
- **Deploys:** Argo CD deploys the whole stack from this Git repo.

Outside dependencies:
- **GitHub:** the repo and Actions, with the CI runner self-hosted on the same Mac (ADR-0002).
- **GHCR:** the image registry.
- **Slack:** where alerts are posted.

```
 Mac (macOS) ─ Colima VM (6 vCPU, 10 GiB) ─ Docker
   ├─ node student-api       type=application         API ×2, Alloy, node-exporter
   ├─ node student-api-m02   type=database            Postgres (CloudNativePG), node-exporter
   └─ node student-api-m03   type=dependent_services  Vault, ESO, CNPG operator, Argo CD,
                                                       Prometheus, Alertmanager, Grafana, Loki,
                                                       kube-state-metrics, Blackbox, node-exporter
```

## Components
| Component | Runs as | Namespace / node | Purpose | Source |
|---|---|---|---|---|
| student-api | Deployment ×2 (init: `wait-for-db`, `migrate`) | `student-api` / application | REST API on :5000, `/metrics` | `helm/student-api/` |
| Postgres 18 | CNPG `Cluster` (1 instance) | `student-api` / database | API data, exporter on :9187 | `helm/values/postgres.yaml` |
| CloudNativePG operator | Deployment | `cnpg-system` / dependent_services | Runs the Postgres cluster | `helm/values/cnpg-operator.yaml` |
| Vault 2.2 | StatefulSet (standalone, file storage) | `vault` / dependent_services | Holds all secrets | `helm/values/vault.yaml`, `scripts/vault.sh` |
| External Secrets Operator | Deployments | `external-secrets` / dependent_services | Copies Vault secrets into k8s Secrets | `helm/values/external-secrets.yaml` |
| Argo CD | Helm release (bootstrap) | `argocd` / dependent_services | Deploys everything below from Git | `helm/values/argocd.yaml`, `argocd/` |
| Prometheus + operator, kube-state-metrics | StatefulSet, Deployments | `observability` / dependent_services | Metrics, alert rules | `helm/values/kube-prometheus-stack.yaml` |
| node-exporter | DaemonSet | `observability` / every node | Node (VM) CPU, disk, network | same |
| Alertmanager | StatefulSet | `observability` / dependent_services | Groups alerts, posts to Slack | same |
| Grafana | Deployment | `observability` / dependent_services | Dashboards (Prometheus, Loki, Alertmanager data sources) | same |
| Loki | StatefulSet (single binary) | `observability` / dependent_services | Log store (API logs only) | `helm/values/loki.yaml` |
| Alloy | DaemonSet | `observability` / application | Ships the API pods' logs to Loki | `helm/values/alloy.yaml` |
| Blackbox exporter | Deployment | `observability` / dependent_services | HTTP probes of API, Argo CD, Vault | `helm/values/blackbox-exporter.yaml` |
| Alert rules + dashboards | PrometheusRule, ConfigMaps | `observability` | Ex 11 alerts and six dashboards | `helm/observability-config/` |

## Request path
```
client ─(make k8s-port-forward :8081)─▶ Service student-api :80 ─▶ pod :5000 (gunicorn, 2 workers) ─▶ Service postgres-cluster-rw :5432 ─▶ Postgres
```
1. **No Ingress yet (B2).** Clients reach the API through `kubectl port-forward` to the Service.
2. **Service:** spreads requests over the 2 API pods (label selector `app.kubernetes.io/name=student-api`).
3. **Pod:** gunicorn hands the request to one of 2 sync workers, and Flask handles it.
4. **Database:** the API connects to `postgres-cluster-rw`, the CNPG primary, with `pool_pre_ping`, so a DB restart doesn't leave dead connections (Ex 7 fix).
5. **Health:** `/healthcheck` answers the kubelet's probes and the Blackbox probe. It doesn't touch the DB (split into liveness and readiness in B2).

## Delivery path
```
PR merged to main ─▶ CI (self-hosted runner): build, test, lint, push ghcr.io/…/student-api:sha-<commit>
  ─▶ job bump-image-tag (GitHub App token): PR "image.tag = sha-<commit>" ─▶ auto-merge when `ci` passes
  ─▶ Argo CD polls Git (~3 min) ─▶ rolls the API Deployment
```
**Who can write at each step:**
- **`main`:** only through a PR (ruleset `protect-main`, required `ci` check).
- **GHCR:** only CI, on `main`.
- **The image tag in Git:** only the GitHub App's PR.
- **The cluster:** only Argo CD. Hand edits are reverted (self-heal).

**Timing:** merge to running pods took 5 min 55 s ([evidence/ex09/02](evidence/ex09/02-release-flow.md)).

**Order:** Argo CD applies the stack in sync waves:

| Wave | Applications |
|---|---|
| 0 | `vault` |
| 1 | `external-secrets`, `cnpg`, `prometheus-crds` |
| 2 | `student-api`, `postgres` |
| 3 | `kube-prometheus-stack`, `loki`, `alloy`, `blackbox-exporter` |
| 4 | `observability-config` |

## Secrets path
| Secret | Lives in | Reaches the pod via | Rotation |
|---|---|---|---|
| DB credentials | Vault `secret/student-api/db` (generated by `make vault-setup`) | ESO `ExternalSecret` → Secret `student-api-db` → API env + CNPG `initdb` | Not rotated (B-phase) |
| Grafana admin | Vault `secret/observability/grafana` | ESO → Secret `grafana-admin` | Not rotated |
| Slack webhook | Vault `secret/observability/alertmanager` (placeholder until `make slack-webhook`) | ESO (1 min refresh) → Secret `alertmanager-slack` → file in Alertmanager | `make slack-webhook` |
| Vault unseal key, root token | `.vault/init.json` on the Mac only (git-ignored) | Used by `scripts/vault.sh` | Never (lab) |
| CI release App key | GitHub repo secret | `bump-image-tag` job | Manual |

How the pieces authenticate:
- **ESO → Vault:** Kubernetes auth, one role per namespace (`student-api`, `observability`), each with a read-only policy for its own path (ADR-0005).
- **Secret values:** they reach Vault on stdin, never as command-line arguments.

## Observability path
- **Metrics:** Prometheus pulls every 30 s from:
  - the API's `/metrics` (ServiceMonitor; workers summed and `url_rule` labels only after PR #22 merges);
  - kubelet and cAdvisor, node-exporter, kube-state-metrics, CoreDNS and the API server;
  - CNPG's exporter (PodMonitor);
  - the Blackbox probes.

  Retention is 2 days / 1.5 GB (ADR-0008).
- **Logs:** Alloy, on the application node, tails only the student-api pods' log files and pushes them to Loki, which keeps 72 h.
- **Dashboards:** Grafana has six dashboards from `helm/observability-config` (generated by `scripts/dashboards.py`).
- **Alerts:** PrometheusRule `student-api-platform` (6 alerts, promtool-tested) → Alertmanager → Slack. Each message carries the runbook link. The chart's default rules are off (ADR-0009).

## Failure domains
| If this fails | Impact | Detected by | Recovery |
|---|---|---|---|
| Postgres pod | API 500s on DB routes | `PodRestarted` (component=postgres), `APIErrorRateHigh` | CNPG restarts it; API recovers by itself |
| Vault pod restarts | Vault **sealed**: no Secret refresh, new pods needing Secrets can't start | `PodRestarted` (vault), Blackbox `probe_success{target="vault"}=0` | `make vault-unseal` |
| One API pod | Half the capacity; Service routes to the other | kube-state "Deployments not fully available" | Deployment replaces it |
| Argo CD | No deploys or self-heal; running apps unaffected | `PodRestarted` (argocd) | Restarts itself |
| `dependent_services` node | Vault, Argo CD and all observability down; API keeps serving (Secrets already in place) | Nothing: Prometheus and Alertmanager are on that node | Restart the node / cluster |
| Colima VM or Mac | Everything down | — | `colima start`, `make cluster-up`, `make vault-unseal` |
| Alertmanager → Slack | Alerts fire but nobody is told | Nothing (no Watchdog) | Check `alertmanager_notifications_failed_total` |

## Known limitations
- **No failover.** Everything runs as one instance (Postgres, Vault, Prometheus, Loki) on one laptop, and three of the "nodes" share one VM.
- **Vault needs a person** after every restart (manual unseal). Its keys sit in a file on the Mac.
- **No Ingress or TLS.** All access is through port-forwards.
- **The monitoring stack can't see its own outage.** It shares the `dependent_services` node with what it watches, and there's no external Watchdog.
- **Retention is short:** 2 days of metrics, 72 h of logs.
- **Alert thresholds are static,** from one load test on an almost empty table.
- **The self-hosted runner only works while the Mac is on** and the owner has started it (ADR-0002).

## Decisions
[ADR-0001](adr/0001-alpine-base-image.md) image base · [0002](adr/0002-self-hosted-runner-public-repo.md) CI runner · [0003](adr/0003-production-box-deploy.md) Vagrant box · [0004](adr/0004-minikube-docker-driver-calico.md) Minikube + Calico · [0005](adr/0005-k8s-secrets-vault-eso.md) Vault + ESO · [0006](adr/0006-helm-cnpg-local-path.md) Helm + CNPG · [0007](adr/0007-argocd-gitops-release-flow.md) Argo CD + release flow · [0008](adr/0008-observability-stack.md) observability stack · [0009](adr/0009-alerting-rules-dashboards-slack.md) alerts, dashboards, Slack
