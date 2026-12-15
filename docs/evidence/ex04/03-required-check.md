# Ex 4 / 03: CI is a required status check on `main`

**Proves:** the `protect-main` ruleset requires the `ci` check, produced by GitHub Actions (`integration_id` 15368), before a PR can merge into `main`. The fork-PR approval backstop from [ADR-0002](../../adr/0002-self-hosted-runner-public-repo.md) is set.

Captured 2026-12-15 by Claude. The rule was added on 2026-12-15 (by Claude, at Akhil's request).

```text
$ gh api repos/{owner}/{repo}/rulesets/28836306 --jq '{name,enforcement,rules:[.rules[]|.type]}'
{"enforcement":"active","name":"protect-main","rules":["deletion","non_fast_forward","pull_request","required_status_checks"]}

$ gh api repos/{owner}/{repo}/rulesets/28836306 --jq '.rules[] | select(.type=="required_status_checks")'
{"parameters":{"do_not_enforce_on_create":false,"required_status_checks":[{"context":"ci","integration_id":15368}],"strict_required_status_checks_policy":false},"type":"required_status_checks"}

$ gh api repos/{owner}/{repo}/actions/permissions/fork-pr-contributor-approval
{"approval_policy":"all_external_contributors"}
```

- `integration_id` 15368 is the `github-actions` app, so a `ci` status posted by any other app or token does not count.
- `strict_required_status_checks_policy: false`: the PR branch doesn't need to be up to date with `main` (solo repo).

**Known consequence (ADR-0002):** CI has path filters and no `pull_request` trigger, so a docs-only PR never gets a `ci` check from a `push` and can't merge. A manual `workflow_dispatch` run does **not** fix this. Tested on PR #9 (2026-12-15): run [49516785908](https://github.com/akhil27051999/student-api-platform/actions/runs/49516785908) (dispatched, re-run after a Docker Hub timeout) passed on the PR head commit, but the PR stayed `BLOCKED` and showed no checks:

```text
$ gh api repos/{owner}/{repo}/commits/d77f687c613d55a82d4ff2551ae4be71c09f68c5/check-runs \
    --jq '.check_runs[]|{name,status,conclusion,app:.app.id,pull_requests:[.pull_requests[].number]}'
{"app":15368,"conclusion":"success","name":"ci","pull_requests":[9],"status":"completed"}

$ gh api graphql -f query='{repository(owner:"akhil27051999",name:"student-api-platform"){pullRequest(number:9){mergeStateStatus mergeable reviewDecision commits(last:1){nodes{commit{statusCheckRollup{state}}}}}}}'
{"mergeStateStatus":"BLOCKED","mergeable":"MERGEABLE","reviewDecision":null,"commits":{"nodes":[{"commit":{"statusCheckRollup":null}}]}}
```

[Likely] GitHub does not count `workflow_dispatch` runs toward a PR's required checks; only the `push` path has been shown to work. **Fixed** in the same PR: path filtering moved from `on.push.paths` into the job, so every push produces a `ci` check (ADR-0002 amendment).
