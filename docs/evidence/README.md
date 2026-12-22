# Evidence

Proof that the system works as documented. Each item is captured from the running system and linked from the roadmap phase it supports.

## Rules
1. **Prefer text over screenshots.** Command output pasted into a ` ```text ` block is searchable and can't be mistaken for a mock-up. Use a screenshot only for a UI (Grafana, ArgoCD, Slack, GitHub Actions).
2. **One claim per item.** The table says what each item proves.
3. **Make it verifiable.** Include the command line with text output; keep the URL bar or time range visible in screenshots.
4. **Redact secrets** (tokens, webhook URLs, Vault keys, passwords) before committing.
5. **Naming:** `docs/evidence/<ex01…ex11 | b1…b8>/<NN>-<what-it-proves>.png|.md`, lowercase with hyphens.
6. **Size:** crop to the relevant panel; keep each image under ~500 KB.

Status key: ⬜ not captured · ✅ captured (linked)

---

## v1 baseline (the "before")
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | v1 image size and HIGH/CRITICAL CVE count | text | [`v1-baseline/01-image.md`](v1-baseline/01-image.md) |
| ✅ | v1 container runs as root (`id`) | text | [`v1-baseline/02-root.md`](v1-baseline/02-root.md) |
| ✅ | v1 runtime image contains pytest (`pip list`) | text | [`v1-baseline/03-runtime-deps.md`](v1-baseline/03-runtime-deps.md) |

---

# Part A: one2n SRE Bootcamp

## Ex 1: REST API
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Test run (incl. negative tests) | text | [`ex01/01-tests.md`](ex01/01-tests.md) |
| ✅ | CRUD on `/api/v1/students` with correct status codes (curl) | text | [`ex01/02-api-crud.md`](ex01/02-api-crud.md) |
| ✅ | `/healthcheck` returns 200 | text | [`ex01/03-healthcheck.md`](ex01/03-healthcheck.md) |
| ✅ | Postman collection green via newman | text | [`ex01/04-postman.md`](ex01/04-postman.md) |

## Ex 2: Container
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Image size and `id` vs v1; no dev deps in runtime | text | [`ex02/01-image-vs-v1.md`](ex02/01-image-vs-v1.md) |
| ✅ | hadolint clean | text | [`ex02/02-hadolint.md`](ex02/02-hadolint.md) |

## Ex 3: One-click local setup
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Fresh clone → one `make` command → API answers | text | [`ex03/01-one-click.md`](ex03/01-one-click.md) |

## Ex 4: CI
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Green run on the self-hosted runner | text | [`ex04/01-ci-run.md`](ex04/01-ci-run.md) |
| ✅ | Semver image in the registry (digest matches CI) | text | [`ex04/02-registry.md`](ex04/02-registry.md) |
| ✅ | `ci` is a required status check on `main` | text | [`ex04/03-required-check.md`](ex04/03-required-check.md) |
| ✅ | Docs-only push: `ci` passes without building (in-job path filter) | text | [`ex04/04-skip-docs-only.md`](ex04/04-skip-docs-only.md) |

## Ex 5: Bare metal (Vagrant)
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Postman run green on :8080 (9 requests, 12 assertions) | text | [`ex05/01-postman.md`](ex05/01-postman.md) |
| ✅ | Nginx log showing both API upstreams, plus failover with one stopped | text | [`ex05/02-nginx-lb.md`](ex05/02-nginx-lb.md) |

## Ex 6: Kubernetes cluster
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | 3 nodes with `type=` labels | text | [`ex06/01-nodes.md`](ex06/01-nodes.md) |
| ✅ | Calico enforces NetworkPolicy (default-deny blocks a pod) | text | [`ex06/02-calico-netpol.md`](ex06/02-calico-netpol.md) |

## Ex 7: Kubernetes manifests
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Pods on the expected nodes; init container ran migrations | text | [`ex07/01-placement.md`](ex07/01-placement.md) |
| ✅ | ExternalSecret Ready via Vault Kubernetes auth; Vault restart + unseal | text | [`ex07/02-eso-vault.md`](ex07/02-eso-vault.md) |
| ✅ | Postman run against the cluster (9/9), plus the pool_pre_ping finding | text | [`ex07/03-postman.md`](ex07/03-postman.md) |

## Ex 8: Helm
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | `helm list -A` (5 releases), pods on the expected nodes, ESO synced, chart checksums | text | [`ex08/01-helm-releases.md`](ex08/01-helm-releases.md) |
| ✅ | Postman run against the Helm stack (9/9), plus a Postgres pod restart | text | [`ex08/02-postman.md`](ex08/02-postman.md) |

## Ex 9: ArgoCD
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Fresh cluster → all apps Synced + Healthy; declarative project/repo/apps; self-heal | text | [`ex09/01-argocd.md`](ex09/01-argocd.md) |
| ✅ | Merge → CI → tag bump → sync → new pods (timestamps) | text | [`ex09/02-release-flow.md`](ex09/02-release-flow.md) |

## Ex 10: Observability stack
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Prometheus targets all UP (23/23), Blackbox and Postgres exporter healthy, Grafana data sources OK | text | [`ex10/01-targets.md`](ex10/01-targets.md) |
| ✅ | App logs (only app logs) in Loki, queried through Grafana | text | [`ex10/02-loki.md`](ex10/02-loki.md) |

## Ex 11: Dashboards and alerts
| # | Proves | Type | File |
|---|---|---|---|
| ✅ | Every alert rule fires on its fault and stays quiet without it (promtool unit tests) | text | [`ex11/01-rules-tests.md`](ex11/01-rules-tests.md) |
| ✅ | API capacity and latency measured in-cluster: the basis for the thresholds | text | [`ex11/02-capacity.md`](ex11/02-capacity.md) |
| ✅ | All six dashboards loaded; every panel's queries return data through Grafana | text | [`ex11/03-dashboards.md`](ex11/03-dashboards.md) |
| ✅ | Fault: Vault pod deleted → `PodRestarted` (critical) in 18 s → Alertmanager → Slack attempted | text | [`ex11/04-fault-vault.md`](ex11/04-fault-vault.md) |
| ✅ | Fault: CPU at 90% → `NodeCPUHigh` after exactly 10 min, one grouped notification, resolved | text | [`ex11/05-fault-cpu.md`](ex11/05-fault-cpu.md) |
| ✅ | Faults on the API: DB down → `APIErrorRateHigh`; table lock → `APILatencyHigh` (p99/p95/p90); load → `APIRequestRateHigh`. Found and fixed unlabelled series diluting the error ratio. | text | [ex11/06-fault-api.md](ex11/06-fault-api.md) |
| ✅ | Postgres pod deleted → `PodRestarted` (critical) → `#alerts` in Slack, FIRING and RESOLVED, 0 failed sends. The first message's label-dump preview and shared description were fixed; a second run was sent in the fixed format. | text + screenshot | [`ex11/07-slack.md`](ex11/07-slack.md), [`07-slack.png`](ex11/07-slack.png) |

---

# Part B: beyond the bootcamp

## B1: CI supply chain
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | Tests against a Postgres service container | screenshot | `b1/01-ci-postgres.png` |
| ⬜ | **Trivy blocked a vulnerable image** + the fix run | screenshot | `b1/02-trivy-blocked.png` |
| ⬜ | `cosign verify` on the pushed image | text | `b1/03-cosign.md` |

## B2: Kubernetes hardening
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | Pod spec: probes, limits, securityContext, QoS class | text | `b2/01-pod-spec.md` |
| ⬜ | `/readyz` 503 with the DB down while `/healthz` stays 200 | text | `b2/02-health.md` |
| ⬜ | **HPA scaling under k6 load** (replicas vs RPS) | screenshot | `b2/03-hpa.png` |
| ⬜ | NetworkPolicy blocks a disallowed connection | text | `b2/04-netpol.md` |
| ⬜ | PDB blocks an eviction | text | `b2/05-pdb.md` |

## B3: GitOps, advanced
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | **Rollback by revert**, timed | text | `b3/01-rollback.md` |
| ⬜ | PreSync migration Job ran before new pods | text | `b3/02-presync.md` |

## B4: SLOs
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | SLO dashboard with error budget remaining | screenshot | `b4/01-slo-dashboard.png` |
| ⬜ | **Burn-rate alert fired on a real injected fault** | screenshot | `b4/02-burn-rate-alert.png` |

## B5: Security policy
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | **Privileged pod rejected by Kyverno** | text | `b5/01-privileged-rejected.md` |
| ⬜ | Unsigned image rejected | text | `b5/02-unsigned-rejected.md` |

## B6: Break it
Evidence lives inside each experiment and postmortem; images go in `b6/<experiment-slug>/`.

## B7: Backup and restore
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | **Timed restore drill** (timestamps, row counts) | text | `b7/01-restore-drill.md` |

## B8: Cloud + cost
| # | Proves | Type | File |
|---|---|---|---|
| ⬜ | `destroy` → `apply` → serving, timed | text | `b8/01-rebuild.md` |
| ⬜ | State locking works | text | `b8/02-state-lock.md` |
| ⬜ | Budget alert configured | screenshot | `b8/03-budget.png` |
| ⬜ | OpenCost before/after rightsizing | screenshot | `b8/04-opencost.png` |
