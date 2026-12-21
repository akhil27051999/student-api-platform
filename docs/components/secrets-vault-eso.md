# Secrets: Vault + External Secrets Operator

Secrets live only in an in-cluster Vault. ESO copies them into Kubernetes Secrets. Nothing secret is in Git or in Helm values ([ADR-0005](../adr/0005-k8s-secrets-vault-eso.md)).

## How it's set up here

**Vault** ([helm/values/vault.yaml](../../helm/values/vault.yaml)). Chart `hashicorp/vault` 0.35.0, Vault 2.2.2. Argo CD Application `vault`, wave 0, namespace `vault`, node `type=dependent_services`.
- Standalone, one pod `vault-0`. `file` storage on a 1Gi PVC (`data-vault-0`), so data survives restarts.
- Listener on port 8200 with TLS off (in-cluster only). No UI, no injector (ESO delivers secrets).
- `authDelegator` on: Vault can call TokenReview for Kubernetes auth.
- Memory: request 128Mi, limit 384Mi ([ADR-0008](../adr/0008-observability-stack.md)).

**Init and unseal: [scripts/vault.sh](../../scripts/vault.sh).** Vault starts **sealed** after every pod restart. Argo CD can't unseal it.
| Command | What it does |
|---|---|
| `make vault-setup` (= `vault.sh setup`) | Waits for `vault-0`, then runs every step below. Each step is skipped if already done. `make argocd-bootstrap` runs it. |
| `vault.sh init` | First time only. 1 key share, threshold 1. Unseal key + root token go to `.vault/init.json` (git-ignored, `0600`). |
| `make vault-unseal` | Unseals with the key from `.vault/init.json`. |
| `vault.sh configure` | KV v2 at `secret/`. Kubernetes auth. Two roles and two read-only policies (table below). |
| `vault.sh seed` | Generates the DB password and the Grafana admin password (random, once). Seeds a **placeholder** Slack webhook. |
| `make slack-webhook` (= `vault.sh slack`) | Prompts for the real Slack URL (not echoed) and stores it. Then forces ESO to re-sync. |
| `vault.sh status` | `initialized`, `sealed`, `version`, `storage_type`. |

Secrets reach Vault on stdin, never as command-line arguments.

**Vault roles** (Kubernetes auth, audience `vault`, token TTL 1h):
| Role | Bound service account | Policy: read-only on |
|---|---|---|
| `student-api` | `student-api/student-api-secrets` | `secret/data/student-api/*` |
| `observability` | `observability/observability-secrets` | `secret/data/observability/*` |

Neither namespace can read the other's secrets.

**ESO** ([helm/values/external-secrets.yaml](../../helm/values/external-secrets.yaml)). Chart `external-secrets` 2.15.0, CRDs on. Application `external-secrets`, wave 1, node `type=dependent_services`. ADR-0005 first installed it as rendered manifests. Since Ex 8 it is the vendored chart ([ADR-0006](../adr/0006-helm-cnpg-local-path.md)).

**SecretStores and ExternalSecrets.** Each namespace has its own SecretStore named `vault`:
| Namespace | ExternalSecret → Secret | Vault path | Refresh | Defined in |
|---|---|---|---|---|
| `student-api` | `student-api-db` | `secret/student-api/db` | 1h | [helm/student-api/templates/secrets.yaml](../../helm/student-api/templates/secrets.yaml) |
| `observability` | `grafana-admin` | `secret/observability/grafana` | 1h | [helm/values/kube-prometheus-stack.yaml](../../helm/values/kube-prometheus-stack.yaml) (`extraManifests`) |
| `observability` | `alertmanager-slack` | `secret/observability/alertmanager` | 1m | same |

`student-api-db` has type `kubernetes.io/basic-auth`. It holds `username`/`password` for CloudNativePG's `initdb` **and** `POSTGRES_USER`/`POSTGRES_PASSWORD`/`POSTGRES_DB` for the API. One Vault secret feeds both ([ADR-0006](../adr/0006-helm-cnpg-local-path.md)). `alertmanager-slack` is mounted into Alertmanager as a file ([alerting.md](alerting.md)).

## How to verify it works

1. SecretStore valid, ExternalSecret synced ([evidence/ex08/01](../evidence/ex08/01-helm-releases.md)):
   ```bash
   make kubectl ARGS="-n student-api get secretstore,externalsecret"
   ```
   ```text
   NAME                                    AGE     STATUS   CAPABILITIES   READY
   secretstore.external-secrets.io/vault   6m48s   Valid    ReadWrite      True

   NAME                                                STORETYPE     STORE   REFRESH INTERVAL   STATUS         READY
   externalsecret.external-secrets.io/student-api-db   SecretStore   vault   1h                 SecretSynced   True
   ```
   Run the same in `-n observability`; expect `grafana-admin` and `alertmanager-slack`.
2. The Secret has the keys for both consumers (values not shown):
   ```text
   kubernetes.io/basic-auth  keys: POSTGRES_DB, POSTGRES_PASSWORD, POSTGRES_USER, password, username
   ```
3. Vault is unsealed:
   ```bash
   scripts/vault.sh status
   ```
   Expect `"initialized": true`, `"sealed": false`, `"version": "2.2.2"`, `"storage_type": "file"` ([evidence/ex07/02](../evidence/ex07/02-eso-vault.md)).
4. No static Vault token in the cluster ([evidence/ex07/02](../evidence/ex07/02-eso-vault.md)): a search of all Secrets for a Vault token key returned `matches: 0`.
5. Restart test ([evidence/ex07/02](../evidence/ex07/02-eso-vault.md)): delete `vault-0` → it comes back `0/1 Running`, `"sealed": true` → `make vault-unseal` prints `{"sealed":false,"progress":0}` → `vault.sh seed` prints `secret/student-api/db exists, leaving it` (data survived).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `vault-0` is `0/1 Running`. Argo CD shows `vault` Progressing. `probe_success{target="vault"}` is 0. `PodRestarted` fires with `component=vault`. | The Vault pod restarted and came back sealed ([evidence/ex11/04](../evidence/ex11/04-fault-vault.md)). | `make vault-unseal`. Existing Secrets keep working meanwhile; new syncs fail. Runbook: [PodRestarted](../runbooks/PodRestarted.md). |
| Vault OOM-killed at a 256Mi limit. | Its cgroup also holds the `vault status` readiness-probe processes, which pile up when the node is slow. | Limit raised to 384Mi (commit `5fec1bc`, [ADR-0008](../adr/0008-observability-stack.md)). |
| `Init:CrashLoopBackOff` on restart, `chown: /vault/data/core: Permission denied` (Ex 7). | A recursive `chown` init container couldn't read Vault's `0700` subdirectories. | Gone since Ex 8: `local-path` storage needs no chown container ([evidence/ex07/02](../evidence/ex07/02-eso-vault.md), [ADR-0006](../adr/0006-helm-cnpg-local-path.md)). |
| ExternalSecret `grafana-admin` doesn't sync, so Grafana has no admin Secret. | The cluster was set up before Ex 10, so Vault has no `secret/observability/grafana` yet (and no `observability` role). | `make vault-setup` once more (README "Observability"). |
| Alertmanager logs `Notify failed ... reason=clientError`. | The Slack webhook in Vault is still the placeholder ([evidence/ex11/04](../evidence/ex11/04-fault-vault.md)). | `make slack-webhook`. |

## Known gaps

| Gap | Closed by |
|---|---|
| Manual unseal after every Vault restart. `.vault/init.json` is the only copy of the unseal key and root token; lose it and Vault's data is gone. | No roadmap item yet ([ADR-0005](../adr/0005-k8s-secrets-vault-eso.md) says auto-unseal with a cloud KMS). [B8](../ROADMAP.md#b8-cloud-iac-and-cost) moves ESO to AWS Secrets Manager. |
| The root token is kept and not revoked. | No roadmap item yet |
| No TLS on the Vault listener. | [B2](../ROADMAP.md#b2-kubernetes-hardening) (cert-manager) |
| Vault is a single pod; no HA. | No roadmap item yet |
| Nobody has reviewed who can read Kubernetes Secrets. | [B5](../ROADMAP.md#b5-security-policy) (RBAC review) |
| DB credentials are never rotated (`seed` leaves an existing secret alone). | No roadmap item yet |
