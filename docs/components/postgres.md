# Postgres (CloudNativePG)

## How it's set up here

Postgres runs on the CloudNativePG (CNPG) operator, not a hand-written StatefulSet. Why CNPG and not `bitnami/postgresql`: Bitnami's free images now publish only `latest`, so the version can't be pinned ([ADR-0006](../adr/0006-helm-cnpg-local-path.md)).

Two Argo CD Applications, both from charts vendored in [helm/vendor/](../../helm/vendor/):

| Application | Chart | Wave | Namespace | Node | Values |
|---|---|---|---|---|---|
| `cnpg` (operator) | `cnpg/cloudnative-pg` 0.30.0 (CNPG 1.31.0) | 1 | `cnpg-system` | `type=dependent_services` | [cnpg-operator.yaml](../../helm/values/cnpg-operator.yaml) |
| `postgres` (the database) | `cnpg/cluster` 0.9.0 | 2 | `student-api` | `type=database` | [postgres.yaml](../../helm/values/postgres.yaml) |

**Operator** ([cnpg-operator.yaml](../../helm/values/cnpg-operator.yaml)): installs its CRDs, watches all namespaces (`clusterWide: true`). Memory 128Mi request / 256Mi limit. Argo CD ignores the webhook `caBundle` fields, which the operator fills in at runtime ([argocd/apps/templates/apps.yaml](../../argocd/apps/templates/apps.yaml)).

**Cluster `postgres-cluster`** ([postgres.yaml](../../helm/values/postgres.yaml)):
| Setting | Value | Why |
|---|---|---|
| Image | `ghcr.io/cloudnative-pg/postgresql:18.7-minimal-trixie` | Pinned, official, arm64. |
| Instances | 1 (`mode: standalone`) | The node budget. A replica is Part B. |
| Storage | 2Gi, StorageClass `local-path` | Volume on the `database` node ([cluster.md](cluster.md)). |
| Placement | `nodeSelector: type=database` | one2n label. |
| Resources | 100m CPU / 256Mi request, 512Mi limit | |
| Superuser | `enableSuperuserAccess: false` | The app connects as the DB owner, never as superuser. |
| `initdb` | database `student_postgres_db`, owner `student_user`, password from Secret `student-api-db` | The Secret comes from Vault through ESO ([secrets-vault-eso.md](secrets-vault-eso.md)). |
| Monitoring | `monitoring.enabled`, `podMonitor.enabled` | CNPG's built-in exporter on `:9187`, scraped by Prometheus through a PodMonitor ([ADR-0008](../adr/0008-observability-stack.md)). |
| CNPG's PrometheusRule | off | Alert rules come from [alerting.md](alerting.md). |
| Backups | off | B7. |

The API connects to Service **`postgres-cluster-rw`** (the primary), port 5432 ([helm/student-api/values.yaml](../../helm/student-api/values.yaml)).

**Exporter choice.** CNPG's built-in exporter (`cnpg_*` metrics) is used instead of a separate `postgres_exporter`. It needs no second DB credential and no extra pod on a full node ([ADR-0008](../adr/0008-observability-stack.md)).

**Order.** CNPG's PodMonitor needs the Prometheus CRDs, so `prometheus-crds` is in wave 1, before `postgres` in wave 2. `initdb` waits for Secret `student-api-db`, which the `student-api` Application (also wave 2) creates.

## How to verify it works

1. The cluster is healthy ([evidence/ex08/01](../evidence/ex08/01-helm-releases.md)):
   ```bash
   make kubectl ARGS="-n student-api get cluster"
   ```
   ```text
   NAME               AGE     INSTANCES   READY   STATUS                     PRIMARY
   postgres-cluster   6m39s   1           1       Cluster in healthy state   postgres-cluster-1
   ```
2. The pod is on the `database` node:
   ```bash
   make kubectl ARGS="-n student-api get pods -o wide"
   ```
   ```text
   postgres-cluster-1   1/1   Running   0   6m38s   10.244.46.135   student-api-m02
   ```
3. The operator is on `dependent_services`: `make kubectl ARGS="-n cnpg-system get pods -o wide"` → `cnpg-cloudnative-pg-...  1/1  Running  student-api-m03`.
4. The exporter is scraped. In Prometheus (`make prometheus-ui`), query `cnpg_collector_up` ([evidence/ex10/01](../evidence/ex10/01-targets.md)):
   ```text
   cnpg_collector_up{cluster="postgres-cluster",...,pod="postgres-cluster-1"}  1
   ```
   On `/targets`: `student-api/postgres-cluster-cluster-podmonitor/0` is `up`.
5. Grafana > Student API Platform > **Postgres (CloudNativePG)**: all 11 panels return data ([evidence/ex11/03](../evidence/ex11/03-dashboards.md)).
6. Restart test ([evidence/ex08/02](../evidence/ex08/02-postman.md)): delete `postgres-cluster-1` → the cluster is Ready again after 13 s, on the same node with the same PVC → 10 of 10 API requests return 200.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| After a Postgres restart, the API returns one `500` per pooled connection (`AdminShutdown`). | Dead pooled connections were reused. | Fixed in the app with `pool_pre_ping` ([api.md](api.md), [evidence/ex07/03](../evidence/ex07/03-postman.md)). |
| One `500` with `connection refused` in the second after Postgres turned Ready (Ex 7, StatefulSet). | The Service didn't route to the new pod yet. | Not seen with CNPG in one run (10/10), but not proven gone ([evidence/ex08/02](../evidence/ex08/02-postman.md)). Tracked in B6. |
| `PodRestarted` fires with `component=postgres` (critical). | The Postgres container restarted or the pod was recreated. | CNPG restarts it. Watch `make kubectl ARGS="-n student-api get cluster postgres-cluster"` until `Cluster in healthy state`. Runbook: [PodRestarted](../runbooks/PodRestarted.md). |
| Postgres pod CPU/memory panel was empty. | cAdvisor on the Docker driver has no `container` label. | Panels select by pod name (commit `df54c6d`, [evidence/ex11/03](../evidence/ex11/03-dashboards.md)). |

The Ex 7 → Ex 8 cutover lost the Ex 7 database (test rows only). The old Postgres PVC was deleted on purpose ([ADR-0006](../adr/0006-helm-cnpg-local-path.md)).

## Known gaps

| Gap | Closed by |
|---|---|
| No backups, no restore drill, no RPO/RTO. | [B7](../ROADMAP.md#b7-backup-and-restore) |
| One instance: no replica, no failover. | [B7](../ROADMAP.md#b7-backup-and-restore) ([ADR-0006](../adr/0006-helm-cnpg-local-path.md) follow-up) |
| Postgres-pod-kill test with requests in flight. | [B6](../ROADMAP.md#b6-break-it-most-valuable-phase) |
| The volume is tied to the `database` node (local-path). The pod can't move to another node with its data. | [B8](../ROADMAP.md#b8-cloud-iac-and-cost) (RDS) |
| No Postgres-specific alerts (connections, replication, disk), only `PodRestarted`. | No roadmap item yet |
