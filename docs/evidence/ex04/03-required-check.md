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

**Known consequence (ADR-0002):** CI has path filters, so a docs-only PR never gets a `ci` check and can't merge on its own. Until the workflow handles that, start the check by hand: `gh workflow run CI --ref <branch>`.
