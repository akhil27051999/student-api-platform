# Journal

## 2026-12-06: planning session (in the v1 repo)

**Did**
- Compared v1 against the 2–5-year DevOps/SRE skills table. Rough coverage: GitOps ~75%, observability ~60%, CI ~30%, local K8s ~25%, IaC ~15%, break-it and backup/cost 0%.
- Found in v1: `.gitignore` ignored `migrations/`, so new Alembic migrations would never be committed (confirmed with `git check-ignore`). Fixed in v1.
- Found in v1: the deployed image tag `d592f0d` doesn't exist in the Git history; an earlier history rewrite broke image→commit traceability.
- Decided to rebuild from scratch as v2 (`student-api-platform`) instead of rewriting v1's history. v1 will be archived, not deleted.

**Learned**
- None recorded. Three questions are open (non-root `USER` vs `/root/.local`; why migrations belong in Git; keeping the tag-bump job off `pull_request` events).

**Stuck on**
- Nothing technical.

## 2026-12-06: scope and repo check (second session)

**Did**
- Found that the GitHub repo `student-api-platform` is v1 renamed: created 2025-08-13, `main` still holds v1's 100+ commits, plus closed PRs #1–#3, 11 Actions runs and tag `legacy-end`. The local v2 commit shares no history with it, so pushing would need a force-push that destroys v1. Plan: rename v1 to `sre-bootcamp-v1`, archive it, push v2 to a fresh repo.
- `main` had no branch protection; merge commits, rebase and squash were all allowed.
- Decided the scope: complete the one2n SRE Bootcamp exercises 1–11 as specified (Part A), then add extras (Part B). Rewrote `ROADMAP.md` and `evidence/README.md` to match.
- Found the clashes between one2n and the agreed practices (self-hosted runner on a public repo; CI tag-bump commit vs the PR-only ruleset). Each one needs an ADR.
- Ran Phase 0 setup: v1 renamed to `sre-bootcamp-v1` and archived; fresh `student-api-platform` created; squash-only merges; ruleset `protect-main` (PR required, no force-push, no deletion). Verified with `gh api`.
- First PR (#1) squash-merged: roadmap aligned with one2n.

**Learned**
- None recorded.

**Stuck on**
- Nothing technical.

## 2026-12-08 → 2026-12-16: Ex 1–9 (summary written 2026-12-22)

Sessions in this period weren't journalled one by one. What happened is in the merged PRs #2–#20, the ADRs 0001–0007 and `docs/evidence/ex01`–`ex09`.

## 2026-12-16 → 2026-12-21: Ex 10 (observability)

**Did**
- Added kube-prometheus-stack, single-binary Loki, Alloy and Blackbox via Argo CD (wave 3), plus CNPG's exporter.

**Learned** (each one a commit on `feat/ex10-observability`)
- The kubelet in a Minikube Docker node sees the whole Colima VM (9.7 GiB), so the scheduler overcommitted and the kernel OOM-killed Vault. Fix: kubelet `system-reserved`, and requests = measured usage.
- Grafana's sidecars need ~100 MB RSS. Vault's cgroup also holds its probe processes.
- Docker-runtime pod logs are symlinks, so Alloy needs both mounts plus `stage.docker`.

## 2026-12-22: Ex 10 evidence, Ex 11 built

**Did**
- Ex 10: evidence (23/23 targets UP, only API logs in Loki), ADR-0008 (with Grafana's Promtail EOL notice), README, roadmap. PR #21.
- Found the API's `/metrics` split per gunicorn worker (scrapes alternated 218/119) and fixed it with Prometheus multiprocess mode. PR #22.
- Ex 11: alert rules in a local chart with promtool unit tests, six generated dashboards, Alertmanager → Slack with the webhook from Vault, runbooks, ADR-0009. Measured API capacity (~570 req/s, p99 111 ms at saturation) and set thresholds from it. Injected two faults: Vault pod deleted (`PodRestarted` in 18 s) and CPU at 90% (`NodeCPUHigh` after 10 min). PR #23.
- Wrote architecture.md, operations.md and components/.

**Learned**
- cAdvisor on Minikube's Docker driver has no `container` label (pod cgroups only).
- `kube_pod_container_state_started` catches recreated pods, which the restart counter misses.
- promtool unit tests compare annotations exactly, so they also pin the Slack text.

**Stuck on**
- Slack proof: needs a real webhook (`make slack-webhook`).
- API fault evidence: needs #22 merged and deployed.

## 2026-12-22: API faults (Ex 11)

**Done**
- #22 merged; image `sha-56b3fb2` run on the Ex 11 branch (same line as release PR #25).
- DB down → `APIErrorRateHigh`; table lock → `APILatencyHigh` p99/p95/p90; load → `APIRequestRateHigh`. All fired, no API restarts ([evidence 06](evidence/ex11/06-fault-api.md)).

**Learned**
- `label!~"a|b"` matches series that don't have the label. Old-image series (no `url_rule`, counters resetting every scrape) turned a 93% error rate into 0.36% for 7 minutes. Fix: `url_rule!~"|a|b"`, with a promtool regression test.
- A load test on a laptop measures the laptop: host load ~9 starved the VM and halved throughput; the Mac sleeping killed a run. `caffeinate` for long tests.
- After a VM pause, kubelet probe timeouts restart Argo CD's repo server; `PodRestarted` caught it and apps showed `Unknown` until it came back.

**Stuck on**
- Slack proof: needs a real webhook (`make slack-webhook`).

## 2026-12-22/23: Slack proof (Ex 11 done)

**Done**
- Real webhook in Vault (v2) through a new `student-api-alerts` app; Postgres pod deleted twice → `PodRestarted` FIRING and RESOLVED in `#alerts`, 4 sends, 0 failures ([evidence 07](evidence/ex11/07-slack.md)).
- The first real message showed a label-dump preview (Alertmanager's default `fallback`) and one description for three components. Fixed in `df2659b`, with a promtool test per component.

**Learned**
- A hidden prompt hides a bad paste too: three "stored" runs had all been rejected by the URL check, and Vault stayed at v1. Check Vault's `current_version`, not the terminal.
- Copying the command out of chat overwrites the URL you'd copied. Read the clipboard after a pause instead.
- Same alert again about a minute after its RESOLVED: the FIRING waited for the old group's 5 m `group_interval`, not the 30 s `group_wait`.
- Rendering the real message in Slack found two defects that promtool can't see. Look at the real output.

**Stuck on**
- Nothing for Ex 11. Rotate the webhook (its URL was echoed in a terminal during setup).
