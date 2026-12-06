# ADR-0002: Self-hosted runner on a public repo: push-only triggers, outside-contributor approval as backstop

- **Status:** Accepted
- **Date:** 2026-12-06
- **Roadmap phase:** 2 (one2n Ex 4)

## Context
one2n Ex 4 requires the CI pipeline to run on a self-hosted GitHub Actions runner. The runner runs on my laptop as my macOS user. The repo is public, so it is visible in my portfolio. GitHub's hardening guide recommends self-hosted runners only for private repos: anyone can fork a public repo, and a fork PR can run arbitrary code on the runner machine. On this machine that code would have my user's access: SSH keys, `gh` credentials, `.env`, the Docker socket.

Constraints:
- `main` is protected by the `protect-main` ruleset, and Ex 4 adds CI as a required status check.
- I am the only collaborator.
- The repo is on a personal account, so runner groups (which restrict a runner to chosen repos or workflows) are not available.
- Making the repo private on the Free plan (not verified) loses ruleset enforcement.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| A: Trigger on `push` (all branches) + `workflow_dispatch` only, no `pull_request`. Also set "Require approval for all external contributors" | Fork PRs trigger nothing in this repo. My own branches still produce check runs on the PR head SHA, so the required check works. The approval setting is enforced by GitHub, not by the workflow file, so a fork that edits the workflow still waits for me | Fork PRs can never pass the required check, so outside contributions can't merge without me re-pushing them. The safety rests on my never approving a fork run |
| B: Keep `pull_request`, rely on the approval setting only | Standard setup; fork PRs get CI after I approve | One mis-click runs untrusted code on my laptop. Every outside PR needs a manual review of its workflow diff first |
| C: Make the repo private | Removes the fork threat entirely | Loses the public portfolio. Rulesets on a private repo need a paid plan |
| D: GitHub-hosted runners for PRs, self-hosted only for `push` to `main` | Untrusted code never touches my laptop | Breaks the one2n requirement that CI runs on the self-hosted runner. Two runner setups to maintain |
| E (do nothing): `pull_request` with default settings | No work | First-time contributors' code can run on my machine after a weak default gate |

## Decision
We will use option A. The CI workflow triggers only on `push` and `workflow_dispatch`, with path filters for the app code. It never uses `pull_request` or `pull_request_target`. The repo's fork-PR policy is set to "Require approval for all external contributors". I will never approve a workflow run from a fork. The runner runs in the foreground (`./run.sh`) only while I'm working; it is not installed as an always-on service.

## Consequences
- Positive: no code from outside this repo runs on my laptop without an explicit action from me. The protection does not depend on the workflow file, which a fork could edit. Required status checks still work for my own PR branches.
- Negative: outside contributors can't get CI on their PRs. The runner still has my full user access, so a compromised dependency (supply chain) in my own build runs with that access. When the runner is offline, jobs queue and PRs wait.
- Negative: path filters plus a required check mean a PR that touches only docs never produces the check and stays blocked. This has to be handled in the workflow design.
- Follow-ups: run the runner as a dedicated low-privilege macOS user, or in a VM (revisit in Ex 5/6). Pin third-party actions by commit SHA.

## Evidence
- GitHub Docs, "Security hardening for GitHub Actions → Hardening for self-hosted runners": "only use self-hosted runners with private repositories".
- Approval policy as set: `gh api repos/akhil27051999/student-api-platform/actions/permissions/fork-pr-contributor-approval` → `{"approval_policy":"all_external_contributors"}`
- Workflow triggers: `grep -A6 '^on:' .github/workflows/ci.yml`