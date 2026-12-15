# ADR-0006: Helm: own chart for the API, CloudNativePG for Postgres, vendored chart archives, local-path storage

- **Status:** Accepted
- **Date:** 2026-12-16
- **Roadmap phase:** one2n Ex 8

## Context
one2n Ex 8 replaces the Ex 7 manifests with Helm: our own chart for the API, community charts for Postgres and Vault, all kept under `helm/`. Constraints: the 3-node Minikube cluster (ADR-0004), Vault + ESO with Kubernetes auth (ADR-0005), arm64 nodes (Apple silicon), a public repo, and Vault's existing data (`.vault/init.json` holds the only unseal key, so the cutover must keep PVC `data-vault-0`).

The obvious Postgres chart, `bitnami/postgresql`, no longer works as a pinned dependency: since Bitnami moved its free images to `bitnamilegacy` / `latest`-only, the chart's default image can't be pinned to a version tag.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Postgres A: `bitnami/postgresql` | Most familiar; one chart | Free images publish only `latest` now: no pinned, reproducible version |
| Postgres B: CloudNativePG (`cnpg/cloudnative-pg` operator + `cnpg/cluster`) | CNCF project; pinned official images (`ghcr.io/cloudnative-pg/postgresql:18.7-minimal-trixie`, arm64); failover, backups and monitoring are switches for Part B | Two releases (operator + cluster); one more controller on the dependent_services node; credentials Secret must be `basic-auth` |
| Postgres C: keep our StatefulSet, wrapped in our chart | Nothing new | Not a community chart (fails the requirement); we'd own backup and failover |
| Charts A: vendor `.tgz` archives + `SHA256SUMS` in `helm/vendor/` | Deploys need no network or `helm repo add`; checksum catches a changed archive; upgrades are a reviewable diff | Binary files in Git (~0.5 MB total) |
| Charts B: `helm repo add` at deploy time | Nothing in Git | A repo or tag can change or vanish under us; deploys need the internet |
| Charts C: umbrella chart with `dependencies:` | One `helm install` | Release order matters here (Vault must be unsealed before ESO syncs; the Secret must exist before Postgres initdb); one release hides that |
| Storage A: keep minikube's `standard` hostpath provisioner | Already there | Every volume lands on the control-plane node regardless of the pod's node; ignores `fsGroup` (Ex 7 needed a root chown init container) |
| Storage B: `local-path` (rancher, minikube addon `storage-provisioner-rancher`), default class | Volume created on the node the pod is scheduled to (`WaitForFirstConsumer`); no chown container | Volumes are tied to a node; a pod can't move to another node with its data (fine: placement is pinned anyway) |

## Decision
We will deploy five Helm releases, in this order, from `make helm-deploy`:

1. `vault` (`hashicorp/vault` 0.35.0, standalone, file storage), then `scripts/vault.sh setup`.
2. `external-secrets` (2.15.0).
3. `cnpg` operator (`cnpg/cloudnative-pg` 0.30.0, CloudNativePG 1.31.0) in `cnpg-system`.
4. `student-api`, our chart in `helm/student-api/`. It holds the Deployment (init containers `wait-for-db` then `migrate`), Service, ConfigMap, the ESO ServiceAccount, the SecretStore, and the ExternalSecret.
5. `postgres` (`cnpg/cluster` 0.9.0, one instance on the database node).

The app chart goes in before Postgres because its ExternalSecret creates Secret `student-api-db`, which CloudNativePG's `initdb` reads. The ExternalSecret renders that one Secret as `kubernetes.io/basic-auth`, with `username`/`password` for CloudNativePG and `POSTGRES_*` for the API, so Vault stays the single source.

Chart archives are vendored in `helm/vendor/` and verified with `make helm-verify`. `local-path` becomes the default StorageClass in `scripts/cluster.sh up`. The Ex 7 manifests are removed from `main`; tag `ex07` keeps them.

## Consequences
- Positive: one command deploys and re-deploys the stack (second run: all releases to revision 2, no pod changes). Every image and chart is pinned.
- Positive: Postgres gets an operator that Part B can extend (backups to object storage, a replica, PodMonitor) by changing values, not by writing new manifests.
- Positive: the Ex 7 root `fix-data-perms` init containers are gone.
- Negative: the cutover lost the Ex 7 Postgres data (test rows only). Vault's data was kept by deleting everything except its PVC and setting that PV to `Retain`.
- Negative: the release order is enforced only by the Makefile. Running `helm install` by hand in the wrong order leaves Postgres waiting for its Secret, or ESO failing until Vault is unsealed. ArgoCD sync waves (Ex 9) will encode the order.
- Negative: not yet tested: a from-scratch `make helm-deploy` on a brand-new cluster, where Vault gets a fresh `local-path` volume. Only the cutover path and a re-run were exercised.
- Follow-ups: migrations as a Helm hook / PreSync Job instead of an init container per replica (B3). CloudNativePG backups and a second instance (B7). Remove the default credentials still present in `app/config.py`.
