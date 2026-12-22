# Argo CD (GitOps deployer)

Argo CD deploys the whole stack from this repo. Change Git, not the cluster: Argo CD reverts manual changes ([ADR-0007](../adr/0007-argocd-gitops-release-flow.md)).

## How it's set up here

**Argo CD itself** ([helm/values/argocd.yaml](../../helm/values/argocd.yaml)). Chart `argo/argo-cd` 10.20.12 (Argo CD v3.6.6), release `argocd`, namespace `argocd`, all pods on `type=dependent_services`.
- Installed **once with Helm** by `make argocd-bootstrap`. It does not manage itself: a self-managed Argo CD can break its own upgrade.
- Dex, notifications and ApplicationSets are off (one user, one cluster).
- `timeout.reconciliation: 180s`: Argo CD polls Git every ~3 minutes. GitHub can't send a webhook into a laptop cluster.
- A Lua health check for `Application` resources in `argocd-cm`. Argo CD doesn't assess Application health by default; without it, a sync wave wouldn't wait for the previous wave to be Healthy.
- `server.insecure: true`: the UI is plain HTTP, reached only by port-forward.
- Controller memory: 352Mi request (measured ~327 MiB), 512Mi limit.

**Bootstrap manifests** ([argocd/bootstrap/](../../argocd/bootstrap/)), applied by hand by `make argocd-bootstrap`:
| File | What |
|---|---|
| `project.yaml` | AppProject `student-api`. Source: this repo only. Destinations: `argocd`, `vault`, `external-secrets`, `cnpg-system`, `student-api`, `observability`, `kube-system`. Cluster-scoped resources allowed (operators install CRDs and webhooks). |
| `repository.yaml` | Repository Secret for the public repo. No credentials. |
| `root.yaml` | Application `root`: renders [argocd/apps/](../../argocd/apps/) (app of apps). Auto-sync with prune and self-heal. |

**App of apps** ([argocd/apps/templates/apps.yaml](../../argocd/apps/templates/apps.yaml), [_app.tpl](../../argocd/apps/templates/_app.tpl)). One child Application per component. Every child has:
- auto-sync with `prune` and `selfHeal`;
- `ServerSideApply=true` and the `ServerSideDiff=true` compare option (defaults added by the API server don't show as drift);
- `CreateNamespace=true`;
- retry: 10 times, backoff 15s × 2, max 5m;
- the `resources-finalizer`, so deleting an Application deletes its resources.

ESO and CNPG also ignore the webhook `caBundle` fields that their controllers fill in at runtime.

**Sync waves.** Each wave waits until the previous one is Healthy:
| Wave | Applications | Why this order |
|---|---|---|
| 0 | `vault` | Everything else needs secrets. Stays Progressing until `make vault-setup` unseals it. |
| 1 | `external-secrets`, `cnpg`, `prometheus-crds` | Operators and CRDs before the resources that use them. |
| 2 | `student-api`, `postgres` | The API's ExternalSecret creates the Secret that Postgres `initdb` reads. CNPG's PodMonitor needs the CRDs from wave 1. |
| 3 | `kube-prometheus-stack`, `loki`, `alloy`, `blackbox-exporter` | [observability.md](observability.md) |
| 4 | `observability-config` | Alert rules and dashboards ([alerting.md](alerting.md)). |

Charts come from the vendored, unpacked directories in [helm/vendor/](../../helm/vendor/), with values from [helm/values/](../../helm/values/). No network access to Helm repos at sync time ([ADR-0006](../adr/0006-helm-cnpg-local-path.md)).

**`make argocd-bootstrap`** ([Makefile](../../Makefile)) does, in order: `make helm-verify` (vendored charts match `SHA256SUMS`) → Helm install of Argo CD → apply project and repository → apply `root` → `make vault-setup` → wait until every child Application exists → wait until all are Healthy (15 min) → wait for the API rollout.

**Test a branch before merging.** Point `root` and all its children at a branch:
```bash
make argocd-bootstrap ARGOCD_REVISION=feat/ex11-dashboards-alerts
```
`sed` replaces both `main  # REVISION` markers in `root.yaml`, and `root` passes the revision to every child. **Re-point to `main`** after the merge by running `make argocd-bootstrap` with no variable. The Ex 9, 10 and 11 evidence was captured with Argo CD tracking the feature branch. Today `main` holds waves 0–2 only; waves 3–4 exist on this branch.

## How to verify it works

1. All Applications Synced and Healthy, each at the expected Git revision:
   ```bash
   make argocd-status
   ```
   ```text
   APP                     WAVE     SYNC     HEALTH    REVISION
   alloy                   3        Synced   Healthy   5fec1bc2e647...
   blackbox-exporter       3        Synced   Healthy   5fec1bc2e647...
   cnpg                    1        Synced   Healthy   5fec1bc2e647...
   external-secrets        1        Synced   Healthy   5fec1bc2e647...
   kube-prometheus-stack   3        Synced   Healthy   5fec1bc2e647...
   loki                    3        Synced   Healthy   5fec1bc2e647...
   postgres                2        Synced   Healthy   5fec1bc2e647...
   prometheus-crds         1        Synced   Healthy   5fec1bc2e647...
   root                    <none>   Synced   Healthy   5fec1bc2e647...
   student-api             2        Synced   Healthy   5fec1bc2e647...
   vault                   0        Synced   Healthy   5fec1bc2e647...
   ```
   (from [evidence/ex10/01](../evidence/ex10/01-targets.md), before Ex 11). On this branch you also see `observability-config` at wave 4. No captured output includes it yet. The second part of the output lists every pod with its node.
2. Self-heal reverts drift. Scale the API by hand; Argo CD puts `replicas` back to 2 ([evidence/ex09/01](../evidence/ex09/01-argocd.md)):
   ```text
   18:54:24 deployment.apps/student-api scaled
   18:54:27 spec.replicas back to 2   {"automated":true}  successfully synced
   ```
3. The repository and Applications come from Git:
   ```bash
   make kubectl ARGS="-n argocd get secret -l argocd.argoproj.io/secret-type=repository"
   ```
   ```text
   secret/repo-student-api-platform   Opaque   3
   ```
4. UI: `make argocd-ui` prints the `admin` password and serves **http://localhost:8443**.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `make argocd-bootstrap` finished before the `student-api` namespace existed (first Ex 9 run). | `root` was Healthy for a moment before it had created its children. | The target now waits for every child Application to exist, then for all to be Healthy (PR #18, [evidence/ex09/01](../evidence/ex09/01-argocd.md)). |
| `vault` stays Progressing; waves 1+ don't start. | Vault is sealed or not initialised. | `make vault-setup` (or `make vault-unseal`). See [secrets-vault-eso.md](secrets-vault-eso.md). |
| A merged release takes ~4–6 minutes to reach the pods. | Argo CD polls Git every 180 s plus jitter; no webhook. | Expected. Measured 5 min 55 s merge-to-pods ([evidence/ex09/02](../evidence/ex09/02-release-flow.md)). |
| `PodRestarted` (warning, `component=argocd`) right after `make argocd-bootstrap`. | The Helm upgrade in the bootstrap recreated `argocd-application-controller-0`. | Expected. It resolves 10 minutes later ([evidence/ex11/04](../evidence/ex11/04-fault-vault.md)). |
| A `kubectl edit` or `kubectl scale` is undone within seconds. | Self-heal. | Change Git instead. |

## Known gaps

| Gap | Closed by |
|---|---|
| Rollback by reverting one commit is not tested or timed. | [B3](../ROADMAP.md#b3-gitops-advanced) |
| Migrations run in an init container, not a `PreSync` Job. | [B3](../ROADMAP.md#b3-gitops-advanced) |
| No canary or automatic rollback of a bad release. | [B6](../ROADMAP.md#b6-break-it-most-valuable-phase) (Argo Rollouts) |
| No TLS on the UI; plain HTTP through a port-forward. | [B2](../ROADMAP.md#b2-kubernetes-hardening) (Ingress + cert-manager) |
| Argo CD doesn't manage itself. The admin login is the generated initial secret, not SSO ([ADR-0007](../adr/0007-argocd-gitops-release-flow.md) follow-ups). | No roadmap item yet |
| One cluster. Re-pointing Argo CD at EKS with values changes only. | [B8](../ROADMAP.md#b8-cloud-iac-and-cost) |
