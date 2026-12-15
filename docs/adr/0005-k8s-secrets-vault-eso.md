# ADR-0005: Kubernetes secrets: in-cluster Vault (standalone, file storage) + ESO with Kubernetes auth; ESO vendored as rendered manifests

- **Status:** Accepted
- **Date:** 2026-12-15
- **Roadmap phase:** one2n Ex 7

## Context
one2n Ex 7 deploys the app with plain manifests and requires DB credentials to come from Vault (in the cluster) through External Secrets Operator. The roadmap adds: use Vault's Kubernetes auth for ESO, not a static token (v1 used a token). Constraints: local 3-node Minikube (ADR-0004), minikube's hostpath storage (ignores `fsGroup`), Helm is Ex 8 so Ex 7 is plain manifests, and the repo is public.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Vault A: dev mode | One container, auto-unsealed, root token known | In-memory: every restart loses all secrets and config; a "production" cluster on dev mode is a red flag |
| Vault B: standalone, file storage on a PVC, manual unseal | Data survives restarts; real init/unseal flow | Sealed after every restart until `make vault-unseal`; unseal key and root token must be kept somewhere |
| Vault C: HA Raft with auto-unseal (cloud KMS) | What real production does | Needs a KMS; 3 Vault pods don't fit the node budget |
| ESO auth A: Kubernetes auth (SA token, audience `vault`) | No long-lived credential; Vault verifies tokens via TokenReview; role bound to one SA + namespace | Vault needs `system:auth-delegator`; more setup |
| ESO auth B: static Vault token in a Secret | Simple | Long-lived credential in the cluster; what v1 did |
| ESO install A: `helm template` of the pinned chart, committed | Plain manifests (fits Ex 7); reviewable diff on upgrade; reproducible (`make k8s-render-eso`) | 34k-line generated file; needs server-side apply (CRDs exceed the client-side annotation limit) |
| ESO install B: `helm install` | Simplest | Not plain manifests; state lives in the cluster, not Git |

## Decision
We will run Vault standalone with file storage on a PVC (Vault B), on the `dependent_services` node, initialised with one key share by `scripts/vault.sh`; the unseal key and root token stay in `.vault/init.json` on this machine (git-ignored, `0600`). ESO authenticates with Kubernetes auth (ESO auth A): role `student-api`, bound to service account `student-api/student-api-secrets`, audience `vault`, policy read-only on `secret/data/student-api/*`. ESO is installed from chart 2.15.0 rendered with `helm template` into `k8s/external-secrets.yml` (ESO install A). The DB credentials are generated once by `scripts/vault.sh seed` and never written to Git.

## Consequences
- Positive: no static Vault token anywhere (checked: 0 matching Secrets, nothing in `k8s/`); secrets survive Vault restarts; least-privilege role; the whole stack comes up with `make k8s-deploy` and re-runs idempotently.
- Negative: after every Vault pod restart the app's secret source is down until someone runs `make vault-unseal`. Existing Secrets keep working (ESO doesn't delete them), but new syncs fail.
- Negative: `.vault/init.json` is a single point of failure: lose it and Vault's data is unrecoverable. Real production uses auto-unseal and doesn't keep a root token.
- Negative: hostpath storage needs a root init container (`fix-data-perms`, CHOWN/FOWNER only) for Vault and Postgres. A recursive chown in it broke restarts; it now touches the top-level directory only.
- Negative: every API replica runs migrations in its init container; concurrent first-time migrations can race. Moving to a PreSync Job (B3) fixes it.
- Follow-ups: back up `.vault/init.json` somewhere safe; revoke the root token once a narrower admin policy exists; TLS on the Vault listener (Part B); app `pool_pre_ping` (found in evidence 03).

## Evidence
- `docs/evidence/ex07/01-placement.md`: pods on the expected nodes; init containers ran.
- `docs/evidence/ex07/02-eso-vault.md`: ExternalSecret synced; Vault role/policy; restart → sealed → unseal → data intact.
- `docs/evidence/ex07/03-postman.md`: Postman 9/9 against the cluster.
