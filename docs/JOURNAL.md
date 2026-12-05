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
