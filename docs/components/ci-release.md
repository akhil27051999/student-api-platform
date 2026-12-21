# CI and release (GitHub Actions, self-hosted runner, GHCR, tag bump)

## How it's set up here

**Workflow:** [.github/workflows/ci.yaml](../../.github/workflows/ci.yaml). Two jobs.

**Triggers:** `push` (every branch and tag) and `workflow_dispatch`. There is **no `pull_request` trigger**. A fork PR must never run code on the owner's laptop ([ADR-0002](../adr/0002-self-hosted-runner-public-repo.md)). The repo also requires approval for all external contributors' workflow runs.

**Job `ci`** (`runs-on: [self-hosted, student-api]`, 20 min timeout)
1. **Detect app changes.** It diffs against the merge-base with `main` on a branch, or against the previous `main` tip on `main`. App paths are `app/`, `migrations/`, `tests/`, `requirements*.txt`, `Dockerfile`, `.dockerignore`, `docker-compose.yaml`, `Makefile` and `ci.yaml`. If none changed, the job passes and skips the rest. This way every push produces the required `ci` check, even for docs-only PRs ([ADR-0002 amendment](../adr/0002-self-hosted-runner-public-repo.md#amendment-2026-12-15-path-filtering-moved-inside-the-job)).
2. `make build` → `make test` (pytest) → `make lint` (ruff + hadolint).
3. Only on `main`: `make docker-login` (with `GITHUB_TOKEN`) → `make push` → `make docker-logout`.

Every step is a `make` target. Third-party actions are pinned by commit SHA.

**Self-hosted runner:** named `akhil-mac`, labels `self-hosted, macOS, ARM64, student-api` ([evidence/ex04/01](../evidence/ex04/01-ci-run.md)). It runs in the foreground (`./run.sh`) **only while the owner is working**. It is not an always-on service. When it is offline, jobs queue and PRs wait ([ADR-0002](../adr/0002-self-hosted-runner-public-repo.md)).

**Images in GHCR:** `make push` ([Makefile](../../Makefile)) pushes two tags to `ghcr.io/akhil27051999/student-api`:
- `1.0.0`: moves with every app build on `main`. Never deploy it.
- `sha-<7-char commit>`: never moves. Deployments pin this one.

`make push` refuses to run with uncommitted changes, so the sha tag always names the commit it was built from. The image also carries the label `org.opencontainers.image.revision` ([docker-compose.yaml](../../docker-compose.yaml)).

**Job `bump-image-tag`** ([ADR-0007](../adr/0007-argocd-gitops-release-flow.md)). It runs only after a push to `main` that pushed an image.
1. Gets a token from a **GitHub App** (`vars.RELEASE_APP_ID`, `secrets.RELEASE_APP_PRIVATE_KEY`). It can't use `GITHUB_TOKEN`: PRs opened with it start no workflow runs, so the bump PR would never get its `ci` check.
2. Replaces `image.tag` in [helm/student-api/values.yaml](../../helm/student-api/values.yaml).
3. Force-pushes branch `bot/image-tag` (only one bump PR exists; the newest wins).
4. Opens or updates the PR `release: student-api sha-<commit>` and turns on auto-merge (squash).

The bump PR changes no app path, so its `ci` run builds nothing and passes. The PR merges, and the release loop ends. Argo CD then deploys it ([argocd.md](argocd.md)).

**Branch protection:** ruleset `protect-main` requires a PR and the `ci` check from GitHub Actions (`integration_id` 15368). No force-push, no deletion ([evidence/ex04/03](../evidence/ex04/03-required-check.md)).

## How to verify it works

1. The runner is registered:
   ```bash
   gh api repos/{owner}/{repo}/actions/runners --jq '.runners[]|{name,os,labels:[.labels[].name]}'
   ```
   ```text
   {"labels":["self-hosted","macOS","ARM64","student-api"],"name":"akhil-mac","os":"macOS"}
   ```
2. A docs-only push passes without building ([evidence/ex04/04](../evidence/ex04/04-skip-docs-only.md)). The "Detect app changes" log ends with:
   ```text
   No app paths changed: build, test, lint and push skipped.
   ```
   Steps 4–9 show `skipped`; the job takes about 19 s.
3. `ci` is required on `main`:
   ```bash
   gh api repos/{owner}/{repo}/rulesets/28836306 --jq '.rules[] | select(.type=="required_status_checks")'
   ```
   ```text
   {"parameters":{...,"required_status_checks":[{"context":"ci","integration_id":15368}],...},"type":"required_status_checks"}
   ```
4. A full release, merge to new pods ([evidence/ex09/02](../evidence/ex09/02-release-flow.md)):
   ```text
   20:06:41  PR #18 merged → main at 633722d
   20:07:46  ci pushed sha-633722d
   20:08:07  PR #19 "release: student-api sha-633722d" opened by app/student-api-release-bot
   20:08:46  PR #19 auto-merged after ci passed
   20:09:10  ci on the merge: nothing built, bump-image-tag skipped (no loop)
   20:12:36  both new API pods Ready on sha-633722d
   ```
   Merge to running pods: **5 min 55 s**. About 4 minutes of that is Argo CD's Git poll.
5. The tag on `main` after a release:
   ```bash
   grep '  tag:' helm/student-api/values.yaml
   ```
   ```text
   6:  tag: sha-633722d
   ```

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A docs-only PR stays `BLOCKED` with no `ci` check (PR #9). A manual `workflow_dispatch` run passed but didn't count. | Path filters in `on.push.paths` meant no run, so no check. GitHub didn't count the dispatch run toward the PR. | Path filtering moved inside the job; every push now makes a `ci` check ([evidence/ex04/03](../evidence/ex04/03-required-check.md), [ADR-0002 amendment](../adr/0002-self-hosted-runner-public-repo.md#amendment-2026-12-15-path-filtering-moved-inside-the-job)). |
| A job fails mid-run with `ConnectionReset`, though every step passed. | The self-hosted runner lost its connection. | Restart the runner (`./run.sh`), then re-run the job ([evidence/ex09/02](../evidence/ex09/02-release-flow.md)). |
| `bump-image-tag` fails at "App token". | The App ID variable or private-key secret is not set. `gh secret set` had silently not run. | Check `gh secret list -R <repo>` and `gh variable list -R <repo>` before the first release ([evidence/ex09/02](../evidence/ex09/02-release-flow.md)). |
| A run fails on a Docker Hub timeout. | Network, while pulling an image. | Re-run the job ([evidence/ex04/03](../evidence/ex04/03-required-check.md)). |
| Pushing 4 tags at once started no run. | GitHub behaviour seen once. A single tag push did start a run. | Push tags one at a time ([evidence/ex04/04](../evidence/ex04/04-skip-docs-only.md)). |
| Jobs sit in "Queued". | The runner is offline: it runs only while the owner works. | Start the runner. |

## Known gaps

| Gap | Closed by |
|---|---|
| Tests use SQLite, not a Postgres service container. | [B1](../ROADMAP.md#b1-ci-supply-chain) |
| No Trivy gate, SBOM or cosign signature. | [B1](../ROADMAP.md#b1-ci-supply-chain) |
| The runner runs as the owner's macOS user, with that user's access. A compromised dependency runs with it ([ADR-0002](../adr/0002-self-hosted-runner-public-repo.md) follow-up). | No roadmap item yet |
| Outside contributors can't get CI on their PRs (by design, ADR-0002). | Not planned |
| The mutable `1.0.0` tag is still pushed. | No roadmap item yet |
| The GitHub App private key is a long-lived repo secret ([ADR-0007](../adr/0007-argocd-gitops-release-flow.md)). | No roadmap item yet |
| One environment, so no promotion step between environments. | [B8](../ROADMAP.md#b8-cloud-iac-and-cost) (`envs/dev` + `envs/prod`) |
