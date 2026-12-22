# Roadmap

`student-api-platform` is a from-scratch rebuild of v1 (`sre-bootcamp-v1`, archived).

It is built in two parts:
- **Part A** completes the [one2n SRE Bootcamp](https://one2n.io/sre-bootcamp) exactly as specified, exercises 1–11.
- **Part B** adds what a production system needs beyond the bootcamp: supply-chain checks, Kubernetes hardening, SLOs, policy, failure testing, backup/restore and cloud.

**What "done" means:** each exercise or phase ends with a **proof** (real command output, a graph, or a written document) committed under `docs/evidence/`. Nothing is done until its proof is in place.

**Rules**
- Every line is typed in this repo when it's committed. Nothing is copied from v1.
- Every change goes in through a short-lived branch, then a PR, then a squash merge. Each one2n exercise ends with a git tag (`ex01` … `ex11`), so a reviewer can check out any exercise exactly as it was submitted.

Status key: ⬜ not started · 🟨 in progress · ✅ done (proof linked)

---

## Phase 0: Repo setup and v1 baseline
- ✅ v1 renamed to `sre-bootcamp-v1` and archived; v2 in a fresh, empty `student-api-platform` repo (2026-12-06).
- ✅ Squash merge only; head branches deleted on merge; ruleset `protect-main` on `main` (PR required, no force-push, no deletion). CI checks become required in Ex 4.
- ⬜ v1 "before" numbers: image size, HIGH/CRITICAL CVE count, `id` inside the container, `pip list` in the runtime image.

**Proof:** `docs/evidence/v1-baseline/`, plus `gh api` output for the ruleset.

---

# Part A: one2n SRE Bootcamp

**Built right from day one.** These cost nothing extra and don't change any one2n requirement:
- Non-root container user
- Alembic migrations committed to Git
- Dependencies locked with pip-tools
- No `latest` tag
- No secrets with default values in code

## Ex 1: Simple REST API
- ✅ Flask app (app factory) with Student CRUD: add, list all, get by ID, update, delete.
- ✅ Versioned routes: `/api/v1/students`. Correct HTTP verbs and status codes (400/404, not 500 on bad input).
- ✅ `/healthcheck` endpoint (unversioned on purpose; see `evidence/ex01/03-healthcheck.md`).
- ✅ Schema migrations (Alembic) create the `students` table.
- ✅ Config from environment variables only (`.env` locally, never committed).
- ✅ Meaningful logs with proper levels.
- ✅ Unit tests for every endpoint (pytest), including negative tests.
- ✅ OpenAPI spec committed (`openapi.yaml`).
- ✅ Postman collection committed (needed from Ex 5).
- ✅ `Makefile` builds, tests and runs locally. README: purpose and local setup.

**Proof:** test run output; curl transcript of CRUD with status codes; healthcheck 200. → [evidence/ex01/](evidence/ex01/)

## Ex 2: Containerise
- ✅ Multi-stage Dockerfile: build stage, then a slim runtime stage (no pytest in runtime).
- ✅ Env vars injected at runtime (`docker run --env-file`), not baked into the image.
- ✅ Image tagged with semver (`1.0.0`), never `latest`.
- ✅ Small image, `.dockerignore`, passes `hadolint`.
- ✅ Make targets for build and run; README updated.
- ✅ Base-image choice (alpine vs slim) → [ADR-0001](adr/0001-alpine-base-image.md) with measured sizes.

**Proof:** image size + `id` output vs v1; hadolint clean. → [evidence/ex02/](evidence/ex02/)

## Ex 3: One-click local dev setup
- ✅ `docker-compose.yml`: API + Postgres (with healthcheck).
- ✅ Bash script with functions that install prerequisites (`docker`, `make`, …).
- ✅ Make targets: start DB → run migrations → build image → run API. `make run` starts the DB and runs migrations first.
- ✅ Good to have: skip if the DB is already up or migrations are already applied.
- ✅ README: prerequisites and target order.

**Proof:** fresh clone → one `make` command → API answers (transcript). → [evidence/ex03/](evidence/ex03/)

## Ex 4: CI pipeline
- ✅ GitHub Actions: build → test → lint → docker login → build + push (Docker Hub or GHCR). Each step calls a `make` target.
- ✅ Runs on a **self-hosted runner** on this laptop.
- ✅ Pipeline runs only on changes under the app's code paths, plus `workflow_dispatch`. Filtering is inside the job so docs-only PRs still get the required check ([ADR-0002 amendment](adr/0002-self-hosted-runner-public-repo.md#amendment-2026-12-15-path-filtering-moved-inside-the-job)).
- ✅ CI checks added as required status checks on `main`.
- ✅ Public repo + self-hosted runner → [ADR-0002](adr/0002-self-hosted-runner-public-repo.md): push-only triggers (no `pull_request`), fork-PR approval required for all external contributors.

**Proof:** a green run on the self-hosted runner; the image in the registry with its semver tag. → [evidence/ex04/](evidence/ex04/)

## Ex 5: Deploy on bare metal (Vagrant)
- ✅ Vagrantfile (UTM on Apple Silicon); treat the box as production. → `vagrant/Vagrantfile`
- ✅ Bash script with functions installs the box's dependencies. → `vagrant/provision.sh`
- ✅ docker-compose + Makefile deploy **2 API containers + 1 Postgres + 1 Nginx** that load-balances them. → `deploy/`, `make deploy`
- ✅ API reachable on port 8080. Nginx config and deploy config committed.
- ✅ Image source, secrets location and replica naming → [ADR-0003](adr/0003-production-box-deploy.md).

**Proof:** Postman run, every endpoint 200; Nginx log showing both upstreams serving. → [evidence/ex05/](evidence/ex05/)

## Ex 6: Kubernetes cluster
- ✅ 3-node Minikube cluster, treated as production. → `scripts/cluster.sh`, `make cluster-up`
- ✅ Node labels: `type=application`, `type=database`, `type=dependent_services`.
- ✅ Driver and CNI → [ADR-0004](adr/0004-minikube-docker-driver-calico.md): Docker driver on Colima (6 CPU / 10 GiB), Calico (NetworkPolicy enforcement verified), project-local kubeconfig.

**Proof:** `kubectl get nodes --show-labels`. → [evidence/ex06/](evidence/ex06/)

## Ex 7: Deploy to Kubernetes (plain manifests)
- ✅ One manifest file per component (`application.yml`, `database.yml`, …) in a clear directory layout. → `k8s/` (at tag `ex07`; Helm replaced it in Ex 8)
- ✅ App + DB in the `student-api` namespace; others in their own namespaces, pinned to the right node.
- ✅ DB migrations run as an **init container** before the app starts.
- ✅ ConfigMap for env vars; DB credentials via **External Secrets Operator** backed by **Vault** running in the cluster.
- ✅ Use Vault's **Kubernetes auth** for ESO, not a static token (v1 used a token). → [ADR-0005](adr/0005-k8s-secrets-vault-eso.md)
- ✅ API exposed through a Service. README: how to deploy.

**Proof:** Postman run against the cluster, all 200; `kubectl get externalsecret` Ready; pods on the expected nodes. → [evidence/ex07/](evidence/ex07/)

## Ex 8: Helm charts
- ✅ Own chart for the API; community charts for Postgres and Vault, vendored under `helm/`. → `helm/student-api/`, `helm/vendor/` (CloudNativePG for Postgres: [ADR-0006](adr/0006-helm-cnpg-local-path.md))
- ✅ The whole stack runs from Helm; the Ex 7 manifests are no longer used. → removed from `main`, kept at tag `ex07`
- ✅ README: how to deploy with Helm.

**Proof:** `helm list -A`; Postman run all 200. → [evidence/ex08/](evidence/ex08/)

## Ex 9: One-click deploys with ArgoCD
- ✅ ArgoCD in the `argocd` namespace on the `dependent_services` node. → `make argocd-bootstrap`, `helm/values/argocd.yaml`
- ✅ Applications and repo secrets created declaratively (manifests in Git), not by clicking in the UI. → `argocd/bootstrap/`, `argocd/apps/` (app of apps, sync waves)
- ✅ ArgoCD treats the Helm charts and values files as the source of truth; auto-sync on. (prune + self-heal)
- ✅ CI job on the self-hosted runner updates the image tag in `values.yaml` and commits it. → `bump-image-tag` in `ci.yaml`, via auto-merged PR (first one: #19)
- ✅ **Decision → ADR:** (a), with a GitHub App token, because `GITHUB_TOKEN` PRs start no `ci` run → [ADR-0007](adr/0007-argocd-gitops-release-flow.md). The ruleset on `main` blocks direct pushes, including CI's tag-bump commit. Choose one and write down why:
  - (a) the job opens a PR that auto-merges once checks pass (keeps the PR trail; recommended), or
  - (b) a ruleset bypass for the Actions bot.
- ✅ The tag-bump job must not run on `pull_request` events. (the workflow has no `pull_request` trigger; the job also requires `push` to `main`)

**Proof:** merge a change → CI → tag bump → ArgoCD sync → new pods on the new image (timestamps). → [evidence/ex09/](evidence/ex09/)

## Ex 10: Observability stack
- ✅ Prometheus, Loki, Grafana in the `observability` namespace on the `dependent_services` node. → four more Argo CD apps (wave 3); kubelet `system-reserved` + requests = measured usage so they fit next to Vault ([ADR-0008](adr/0008-observability-stack.md))
- ✅ Promtail ships **only application logs** to Loki. → **Alloy**, Promtail's successor ([ADR-0008](adr/0008-observability-stack.md)): DaemonSet on the `application` node, only pods labelled `app.kubernetes.io/name=student-api`
- ✅ Postgres exporter; Blackbox exporter for internal endpoints (API, ArgoCD, Vault). → CloudNativePG's built-in exporter + PodMonitor; `probe_success` 1 for all three
- ✅ kube-state-metrics and node metrics scraped. (node-exporter, kubelet/cAdvisor on all three nodes; Minikube's 127.0.0.1-only control-plane targets are off)
- ✅ Grafana data sources: Prometheus and Loki. Charts and configs in Git. README updated. → `helm/values/`, `helm/vendor/`, README "Observability"

**Proof:** Prometheus targets page all UP; app logs in Grafana Explore. → [evidence/ex10/](evidence/ex10/) (23/23 targets UP; text from the targets API and Loki queried through Grafana instead of screenshots)

## Ex 11: Dashboards and alerts
- ✅ Dashboards: DB, application error logs, node, kube-state, Blackbox (uptime, latency). → six generated dashboards (`scripts/dashboards.py`), plus a Student API dashboard; all panels checked through Grafana
- ✅ Alerts: → `helm/observability-config` (PrometheusRule, promtool unit tests: `make rules-check`)
  - Disk and CPU above a threshold (`NodeDiskUsageHigh`, `NodeCPUHigh`; CPU fault-injected)
  - Error-rate spike over the last 10 minutes (`APIErrorRateHigh`)
  - p90/p95/p99 latency above thresholds (`APILatencyHigh`, one rule per quantile)
  - Request count above a threshold (`APIRequestRateHigh`)
  - DB, Vault and ArgoCD restarts (`PodRestarted`; Vault fault-injected)
- ✅ Alerts post a descriptive message to Slack. Thresholds are written down with the reason for each one. → thresholds: [runbooks table](runbooks/README.md), [ADR-0009](adr/0009-alerting-rules-dashboards-slack.md); Alertmanager sends to Slack with the webhook from Vault; a real Postgres fault posted FIRING and RESOLVED to `#alerts`, and the first message's defects (label-dump preview, shared description) were fixed ([evidence 07](evidence/ex11/07-slack.md)).
- ✅ Dashboards and alert rules stored in Git.
- ✅ API alerts fault-injected on the cluster: DB down, table lock, load ([evidence](evidence/ex11/06-fault-api.md)). Found that series without `url_rule` diluted the error ratio; fixed with a regression test.

**Proof:** a Slack message from a real fired alert (inject the fault, capture the timestamps). → [evidence/ex11/](evidence/ex11/) (rule tests, capacity, dashboards, Vault, CPU and API faults, and the Slack message: all done)

**Part A complete → tag `one2n-complete`.**

---

# Part B: beyond the bootcamp

## B1: CI supply chain
- ⬜ Tests run against a **Postgres service container**, not SQLite.
- ⬜ Trivy scan fails the build on HIGH/CRITICAL; each `.trivyignore` entry needs a written reason.
- ⬜ SBOM; cosign signing; the image also carries its commit SHA, so every running image maps to a commit.

**Proof:** **a run where Trivy blocked a vulnerable image**, plus the fix; `cosign verify` output.

## B2: Kubernetes hardening
- ⬜ Split `/healthcheck` into liveness (`/healthz`, no DB) and readiness (`/readyz`, DB reachable); probes wired.
- ⬜ Requests/limits; securityContext (`runAsNonRoot`, `readOnlyRootFilesystem`, `allowPrivilegeEscalation: false`, drop ALL).
- ⬜ Postgres as a StatefulSet with a PVC (or the community chart's; ADR either way).
- ⬜ HPA, PDB, NetworkPolicy (default-deny + explicit allows), Ingress + cert-manager TLS.
- ⬜ Structured JSON logs with a request ID.
- ⬜ k6 load test; watch the HPA scale.

**Proof:** replicas vs RPS under k6; a connection blocked by NetworkPolicy; PDB blocking an eviction; QoS class in `kubectl describe pod`.

## B3: GitOps, advanced
- ⬜ App-of-apps; sync waves; migrations move from the init container to a `PreSync` Job (ADR: why).
- ⬜ **Rollback by reverting one commit**, timed.

## B4: SLOs
- ⬜ One availability SLI and one latency SLI; targets based on Ex 11 data; 30-day window.
- ⬜ Recording rules; multi-window, multi-burn-rate alerts that replace the static thresholds; each alert has a `runbook_url`.

**Proof:** SLO dashboard; **a burn-rate alert that fired on a real injected fault**.

## B5: Security policy
- ⬜ Kyverno: disallow privileged pods, require non-root, require limits, verify cosign signatures.
- ⬜ RBAC review: who can read Secrets.

**Proof:** a privileged pod rejected; an unsigned image rejected.

## B6: Break it (most valuable phase)
For each fault: steady state → hypothesis → inject → observe → recover → postmortem.
- ⬜ Kill the Postgres pod
- ⬜ OOM the API
- ⬜ Bad release (Argo Rollouts canary + auto rollback)
- ⬜ Drain a node
- ⬜ Break DNS or expire a cert

## B7: Backup and restore
- ⬜ `pg_dump` CronJob → MinIO; Velero for namespace + PVC.
- ⬜ **Timed restore drill** into a fresh namespace; RPO and RTO written down.

## B8: Cloud, IaC and cost
⚠️ Create an AWS Budget alert before the first `apply`; run `terraform destroy` after each session.
- ⬜ Terraform remote state with locking; modules; `envs/dev` + `envs/prod`; EKS + RDS; IRSA or Pod Identity; ESO → AWS Secrets Manager.
- ⬜ ArgoCD re-pointed at EKS with only values changes; OpenCost rightsizing.

**Proof:** `destroy` → `apply` → serving, timed; cost before/after rightsizing.

---

## Deliberately left out
- **Kustomize alongside Helm:** pick one and be able to explain the trade-off.
- **A second language for the resume:** only add a language you can defend under questioning.
