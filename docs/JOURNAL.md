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
