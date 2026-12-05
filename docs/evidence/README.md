# Evidence

Proof that the system works as documented. Each item is captured from the running system and linked from the roadmap phase it supports.

## Rules
1. **Prefer text over screenshots.** Command output pasted into a ` ```text ` block is searchable and can't be mistaken for a mock-up. Use a screenshot only for a UI (Grafana, ArgoCD, Slack, GitHub Actions).
2. **One claim per item.** The table says what each item proves.
3. **Make it verifiable.** Include the command line with text output; keep the URL bar or time range visible in screenshots.
4. **Redact secrets** (tokens, webhook URLs, Vault keys, passwords) before committing.
5. **Naming:** `docs/evidence/<phase>/<NN>-<what-it-proves>.png|.md`, lowercase with hyphens.
6. **Size:** crop to the relevant panel; keep each image under ~500 KB.

Status key: ⬜ not captured · ✅ captured (linked)

---

## v1 baseline (the "before")
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | v1 image size and HIGH/CRITICAL CVE count | text | `v1-baseline/01-image.md` |
| ⬜ | v1 container runs as root (`id`) | text | `v1-baseline/02-root.md` |
| ⬜ | v1 runtime image contains pytest (`pip list`) | text | `v1-baseline/03-runtime-deps.md` |

## Phase 1: App and container
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | Test run (incl. negative tests) | text | `phase1/01-tests.md` |
| ⬜ | CRUD end to end with correct status codes (curl transcript) | text | `phase1/02-api-crud.md` |
| ⬜ | Image size + CVEs vs v1 | text | `phase1/03-image-vs-v1.md` |
| ⬜ | Runs as non-root; no dev deps in runtime | text | `phase1/04-non-root-deps.md` |
| ⬜ | `/healthz` 200 and `/readyz` 503 with DB stopped | text | `phase1/05-health.md` |
| ⬜ | JSON log line with request ID | text | `phase1/06-json-log.md` |
| ⬜ | Compose stack healthy (`docker compose ps`) | text | `phase1/07-compose.md` |

## Phase 2: CI
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | Tests against a Postgres service container | screenshot | `phase2/01-ci-postgres.png` |
| ⬜ | **Trivy blocked a vulnerable image** + the fix run | screenshot | `phase2/02-trivy-blocked.png` |
| ⬜ | `cosign verify` on the pushed image | text | `phase2/03-cosign.md` |
| ⬜ | Tag bump arrives as a PR | screenshot | `phase2/04-tag-bump-pr.png` |
| ⬜ | Pipeline duration | text | `phase2/05-duration.md` |

## Phase 3: Local Kubernetes
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | Pod spec: probes, limits, securityContext, QoS class | text | `phase3/01-pod-spec.md` |
| ⬜ | **HPA scaling under k6 load** (replicas vs RPS) | screenshot | `phase3/02-hpa.png` |
| ⬜ | NetworkPolicy blocks a disallowed connection | text | `phase3/03-netpol.md` |
| ⬜ | PDB blocks an eviction | text | `phase3/04-pdb.md` |
| ⬜ | Ingress serving the API | text | `phase3/05-ingress.md` |

## Phase 4: GitOps
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | ArgoCD apps Synced + Healthy | screenshot | `phase4/01-argocd.png` |
| ⬜ | Tag-bump PR → sync → new pods on the new image | text | `phase4/02-release-flow.md` |
| ⬜ | **Rollback by revert**, timed | text | `phase4/03-rollback.md` |
| ⬜ | PreSync migration Job ran before new pods | text | `phase4/04-presync.md` |

## Phase 5: Observability + SLOs
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | SLO dashboard with error budget remaining | screenshot | `phase5/01-slo-dashboard.png` |
| ⬜ | **Burn-rate alert fired on a real injected fault** | screenshot | `phase5/02-burn-rate-alert.png` |
| ⬜ | Logs queryable by JSON field in Loki | screenshot | `phase5/03-loki.png` |
| ⬜ | Dashboards provisioned from Git | text | `phase5/04-dashboards-as-code.md` |

## Phase 6: Security
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | **Privileged pod rejected by Kyverno** | text | `phase6/01-privileged-rejected.md` |
| ⬜ | Unsigned image rejected | text | `phase6/02-unsigned-rejected.md` |
| ⬜ | ESO uses Vault Kubernetes auth | text | `phase6/03-vault-k8s-auth.md` |

## Phase 7: Break it
Evidence lives inside each experiment and postmortem; images go in `phase7/<experiment-slug>/`.

## Phase 8: Backup and restore
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | **Timed restore drill** (timestamps, row counts) | text | `phase8/01-restore-drill.md` |

## Phase 9: Cloud + cost
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | `destroy` → `apply` → serving, timed | text | `phase9/01-rebuild.md` |
| ⬜ | State locking works | text | `phase9/02-state-lock.md` |
| ⬜ | Budget alert configured | screenshot | `phase9/03-budget.png` |
| ⬜ | OpenCost before/after rightsizing | screenshot | `phase9/04-opencost.png` |
