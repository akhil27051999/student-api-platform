# ADR-0007: Argo CD app of apps over vendored charts; CI bumps the image tag through an auto-merged PR opened by a GitHub App

- **Status:** Accepted
- **Date:** 2026-12-16
- **Roadmap phase:** one2n Ex 9

## Context
one2n Ex 9 makes Argo CD the deployer. Its Applications and repo secrets must be declared in Git, the Helm charts and values files are the source of truth, and auto-sync is on. A CI job on the self-hosted runner must update the image tag in `values.yaml` and commit it.

Constraints:
- `main` is protected by ruleset `protect-main`: changes go in by PR, the `ci` check is required, and 0 approvals are needed.
- Charts are vendored as `.tgz` files with checksums (ADR-0006).
- Vault starts sealed and needs a manual unseal (ADR-0005).
- The cluster is a laptop Minikube that GitHub can't reach.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Layout A: app of apps (one `root` Application rendering five children, ordered by sync waves) | One thing applied by hand; the Ex 8 release order becomes sync waves in Git | Argo CD doesn't assess Application health by default, so a custom health check is needed for waves to wait |
| Layout B: five independent Applications | Simple | No ordering: ESO and Postgres start before Vault and the Secret exist, and rely on retries |
| Layout C: ApplicationSet | Scales to many apps/clusters | One cluster, five apps: more machinery than value |
| Charts A: unpack the vendored `.tgz` files next to themselves; Applications point at the directories | Keeps vendoring (no network at sync time); upgrades show as a readable diff | ~6 MB of chart files in Git; dirs must match the archives, so `make helm-verify` checks every file |
| Charts B: Applications pull from the upstream Helm repos | Nothing vendored | Drops ADR-0006: an upstream change or outage changes or breaks deploys |
| Charts C: wrapper chart per component with the `.tgz` in `charts/` | One archive, no unpacked copy | Values nest under the dependency name; Argo CD may still run `helm dependency build` and reach the network |
| Tag bump A: CI opens a PR, and auto-merge merges it once `ci` passes; token from a GitHub App | Keeps the PR trail for every release; short-lived tokens scoped to one repo | One-time App setup; repo setting "allow auto-merge" on |
| Tag bump B: CI pushes straight to `main` through a ruleset bypass | Fastest | Releases skip review and checks; a bypass actor weakens the ruleset for everything it does |
| Token A: `GITHUB_TOKEN` | Built in | Pushes and PRs made with it start no workflow runs, so the bump PR never gets `ci` and auto-merge waits forever |
| Token B: fine-grained PAT | Easy | Long-lived, tied to a person, and commits show as that person |
| Token C: GitHub App (contents + pull-requests write, this repo only) | Tokens expire after an hour; the bot is a distinct author | Setup in the GitHub UI; the private key is a repo secret |

## Decision
**Layout A + Charts A.** Argo CD itself is installed once with Helm by `make argocd-bootstrap`. It is not self-managed: an Argo CD that manages itself can break its own upgrade, and that's a Part B topic. The same target applies three manifests from `argocd/bootstrap/`: an AppProject, the repository Secret (public repo, so no credentials), and `root`. `root` renders `argocd/apps`, one child Application per component:

| Wave | Applications |
|---|---|
| 0 | `vault` |
| 1 | `external-secrets`, `cnpg` |
| 2 | `student-api`, `postgres` |

Every child Application has auto-sync with prune and self-heal, server-side apply and server-side diff, and retries. An `argocd-cm` health check for Applications makes each wave wait for the previous one to be Healthy. Vault blocks wave 0 until `make vault-setup` unseals it, which is the one manual step.

**Tag bump A + Token C.** After a push to `main` that pushed a new image, the `bump-image-tag` job:
1. gets a GitHub App token;
2. edits `image.tag` in `helm/student-api/values.yaml`;
3. force-pushes branch `bot/image-tag`, so only one bump PR exists and the newest wins;
4. opens or updates the PR and enables auto-merge (squash).

The bump PR starts its own `ci` run. That run sees no app paths changed and passes, and the PR merges. The merge to `main` again builds nothing, so the release loop ends. Argo CD polls Git every ~3 minutes and rolls the Deployment.

## Consequences
- Positive: a fresh cluster goes from `make cluster-up` + `make argocd-bootstrap` to all apps Synced/Healthy with no other commands. Manual drift is reverted (scaling the API to 1 was undone in 3 s). Every release is a PR on `main` naming the image and the commit it was built from.
- Negative: Vault still needs a person after every restart, and Argo CD shows `vault` as Progressing until then. Auto-unseal is the real fix (Part B).
- Negative: up to ~3 minutes plus CI time from merge to deploy, because there's no webhook into a laptop cluster.
- Negative: the App's private key is a long-lived secret in the repo settings. Anyone who can change workflows on `main` can use it, and that is already gated by the ruleset.
- Negative: Argo CD's admin password is the generated initial secret, and the UI is plain HTTP through a port-forward. That's acceptable for a local lab, but not anywhere else.
- Follow-ups: let Argo CD manage itself; replace the initial admin secret with SSO or a declared admin; add an image updater, or a promotion step between environments, once there is more than one environment.
