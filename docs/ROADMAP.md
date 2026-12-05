# Roadmap

`student-api-platform` is a from-scratch rebuild of [v1](https://github.com/akhil27051999/Zero-to-Prod-on-AWS-a-GitOps-delivered-REST-API-on-EKS). v1 got the tools running. v2 rebuilds the same system to the standard expected of a system that is operated in production, one phase at a time.

**What "done" means:** every phase ends with a **proof** (real command output, a graph, or a written document) committed under `docs/evidence/`. A phase isn't done until its proof is in place.

**Rule:** every line is typed in this repo, when it's committed. No copying from v1.

Status key: ⬜ not started · 🟨 in progress · ✅ done (proof linked)

---

## Phase 0: Repo setup and v1 baseline (½ day)
- ⬜ GitHub repo, README stating what this is and linking v1, `.gitignore`.
- ⬜ Repo settings: squash merge only; branch protection on `main` (PR required, CI must pass once CI exists).
- ⬜ Capture v1's "before" numbers: image size, HIGH/CRITICAL CVE count, `id` inside the container (root), a `kubectl describe pod` excerpt showing no probes, limits or securityContext.

**Proof:** `docs/evidence/v1-baseline/`.

---

## Phase 1: App and container (wk 1–2)
**App**
- ⬜ Flask app factory, SQLAlchemy model, Alembic migrations (committed!), CRUD on `/students`.
- ⬜ Input validation and proper status codes (400/404/409, not 500 on bad input).
- ⬜ Tests with pytest, including negative tests (one violation per test).
- ⬜ `/healthz` (process alive, no DB), `/readyz` (DB reachable), `/metrics` (Prometheus).
- ⬜ Structured JSON logs to stdout, with a request ID.
- ⬜ Config from environment variables only; no secrets with default values in code.
- ⬜ Dependencies: `requirements.in` / `requirements-dev.in` → locked with pip-tools.

**Container**
- ⬜ Multi-stage Dockerfile; runtime stage contains only runtime deps.
- ⬜ Non-root user with a fixed UID/GID; ownership set with `COPY --chown`.
- ⬜ `.dockerignore`; copy only what the app needs.
- ⬜ Base-image decision (alpine vs slim) → ADR-0001 with measurements.
- ⬜ Docker Compose: app + Postgres (healthcheck) + nginx; migrations run as a one-off step, not at app start.

**Proof:** before/after vs v1 (image size, CVEs, UID); `/healthz` 200 and `/readyz` 503 with the DB stopped; a JSON log line; test run output.
**Read:** Flask "Application Factories"; Docker "Building best practices"; pip-tools README.
**Interview Qs:** Why non-root? What's in your image? Liveness vs readiness: which one checks the DB? Why JSON logs?

---

## Phase 2: CI (wk 3)
- ⬜ GitHub-hosted runners.
- ⬜ Lint (ruff) → tests against a **Postgres service container** → build → Trivy scan (fail on HIGH/CRITICAL) → SBOM → push → cosign sign.
- ⬜ Image tagged with the full commit SHA. Every running image maps to a commit.
- ⬜ PRs run lint/test/build/scan only. Pushes to `main` publish and open a **PR that bumps the image tag** in the deploy config.
- ⬜ `.trivyignore` entries need a written justification.

**Proof:** pipeline duration; **a run where Trivy blocked a vulnerable image**, plus the fix; `cosign verify` output; a tag-bump PR.
**Read:** GitHub "Creating PostgreSQL service containers"; Trivy "Container image scanning"; Sigstore cosign quickstart.
**Interview Qs:** Do your tests match prod? How do you secure the supply chain? How do you know which commit is running?

---

## Phase 3: Local Kubernetes (wk 4–5)
- ⬜ kind or Minikube with an **enforcing CNI** (Calico/Cilium). Write down which one and why.
- ⬜ Helm chart for the app: probes wired to `/healthz` and `/readyz`, requests/limits, securityContext (`runAsNonRoot`, `readOnlyRootFilesystem`, `allowPrivilegeEscalation: false`, drop ALL).
- ⬜ Postgres as a **StatefulSet** with a PVC (or an upstream chart; ADR either way).
- ⬜ Migrations as a Kubernetes Job, not run inside app startup.
- ⬜ HPA (metrics-server), PDB, NetworkPolicy (default-deny + explicit allows), Ingress.
- ⬜ k6 load test; watch the HPA scale.

**Proof:** replicas vs RPS graph under k6; a connection blocked by NetworkPolicy; PDB blocking an eviction; `kubectl describe pod` showing the QoS class.
**Read:** K8s docs: Probes, Resource Management, Security Context, StatefulSets, HPA walkthrough, Network Policies; k6 docs.
**Interview Qs:** OOMKilled vs CPU throttling? QoS classes? What does a PDB protect? Why didn't my NetworkPolicy work?

---

## Phase 4: GitOps (wk 6)
- ⬜ ArgoCD app-of-apps; prod runs a pinned image tag that a PR bumps.
- ⬜ Sync waves: namespace/secrets → DB → migration Job (`PreSync`) → app.
- ⬜ **Rollback by reverting one commit**, timed.
- ⬜ cert-manager (self-signed / local CA) for Ingress TLS.

**Proof:** revert commit + `argocd app history` + rollback time.
**Read:** ArgoCD "App of Apps", "Sync Phases and Waves", "Resource Hooks"; cert-manager docs.
**Interview Qs:** How do you roll back? Where do migrations run, and what if one fails halfway? Push vs pull CD?

---

## Phase 5: Observability and SLOs (wk 7–8)
- ⬜ kube-prometheus-stack, Loki + Alloy (or Promtail), Grafana. All config in Git, dashboards as code.
- ⬜ One availability SLI and one latency SLI; SLO targets based on measured data; 30-day window.
- ⬜ Recording rules; **multi-window, multi-burn-rate alerts** → Slack, each with a `runbook_url`.
- ⬜ *Optional:* a second service plus OpenTelemetry + Tempo, so traces cross more than one hop.

**Proof:** SLO dashboard; **a burn-rate alert that fired on a real injected fault**.
**Read:** SRE Workbook "Implementing SLOs", "Alerting on SLOs"; Prometheus "Recording rules".
**Interview Qs:** SLI vs SLO vs SLA? Error budget policy? Why multi-window alerts?

---

## Phase 6: Security (wk 9)
- ⬜ Vault with **Kubernetes auth** for ESO from day one (no static token).
- ⬜ Kyverno: disallow privileged, require non-root, require limits, **verify cosign signatures**.
- ⬜ RBAC review: who can read Secrets.

**Proof:** a privileged pod rejected; an unsigned image rejected.
**Read:** Vault "Kubernetes auth method"; ESO Vault provider; Kyverno "Verify Images".
**Interview Qs:** How does a pod get a secret without a static key? What stops a privileged pod?

---

## Phase 7: Break it. **The most valuable phase.** (wk 10–11)
For each fault: steady state → hypothesis → inject → observe → recover → postmortem.

| # | Fault | What it tests |
|---|---|---|
| ⬜ 1 | Kill the Postgres pod | readiness, reconnects, alerting, PVC |
| ⬜ 2 | OOM the API | limits, restarts, alerting |
| ⬜ 3 | Bad release (500s on one route) | Argo Rollouts canary + auto rollback |
| ⬜ 4 | Drain a node | PDB, scheduling |
| ⬜ 5 | Break DNS or let a cert expire | dependency-failure diagnosis |

**Proof:** 5 experiments + postmortems, each with real timestamps and an implemented action item.
**Read:** Principles of Chaos Engineering; SRE Book "Postmortem Culture"; Argo Rollouts "Canary", "Analysis".

---

## Phase 8: Backup and restore (wk 12)
- ⬜ `pg_dump` CronJob → MinIO (S3 in phase 9); Velero for namespace + PVC.
- ⬜ **Timed restore drill** into a fresh namespace; RPO and RTO written down.

**Proof:** drill log with timestamps and row counts.
**Read:** Postgres "Backup and Restore"; Velero docs.

---

## Phase 9: Cloud, IaC and cost (wk 13–14)
⚠️ Create an AWS Budget alert before the first `apply`. EKS and NAT bill hourly; `terraform destroy` after each session.

- ⬜ Remote state (S3 with locking), modules (`network`, `eks`, `rds`), `envs/dev` and `envs/prod`.
- ⬜ EKS + RDS; IRSA or Pod Identity; ESO → AWS Secrets Manager; external-dns + Let's Encrypt.
- ⬜ ArgoCD re-pointed at EKS; manifests from phases 3–8 need only values changes.
- ⬜ OpenCost; rightsize based on observed usage.

**Proof:** `destroy` → `apply` → serving, timed; cost before/after rightsizing; budget alert.
**Why last:** everything before this phase is portable and free. Cloud is done once, with proven manifests.

---

## Deliberately left out
- **Kustomize alongside Helm:** pick one and be able to explain the trade-off.
- **A Go service for the resume:** only add a language you can defend under questioning.
