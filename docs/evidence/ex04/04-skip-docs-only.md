# Ex 4 / 04: docs-only change, `ci` passes without building

**Proves:** after the ADR-0002 amendment (path filtering moved from `on.push.paths` into the job), a push that changes only docs still produces a green `ci` check, and the build, test, lint and push steps are skipped. So docs-only PRs can merge, and the pipeline still only runs for app changes.

Captured 2026-12-15 by Claude.

## Docs-only branch push
Run [49598156415](https://github.com/akhil27051999/student-api-platform/actions/runs/49598156415), from pushing commit `064c1e1` on branch `docs/ex04-skip-evidence` (this evidence PR). The branch changes only docs, compared against its merge-base with `main`:

```text
$ gh api repos/{owner}/{repo}/actions/runs/49598156415/jobs --jq '.jobs[]|{runner_name,started_at,completed_at,steps:[.steps[]|"\(.number) \(.name): \(.conclusion)"]}|tojson'
{"completed_at":"2026-12-15T17:07:26Z","runner_name":"akhil-mac","started_at":"2026-12-15T17:07:07Z","steps":["1 Set up job: success","2 Run actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1: success","3 Detect app changes: success","4 Build image: skipped","5 Unit tests: skipped","6 Lint: skipped","7 Log in to GHCR: skipped","8 Push image: skipped","9 Log out of GHCR: skipped","18 Post Run actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1: success","19 Complete job: success"]}

Detect app changes (log):
changed files since 7bc2df329bc25dfdc796e59646e374ba308e8a26:
  docs/evidence/README.md
  docs/evidence/ex04/01-ci-run.md
  docs/evidence/ex04/04-skip-docs-only.md
No app paths changed: build, test, lint and push skipped.
```

19 s on the runner, against ~1 min for a full build/test/lint run (PR #10's run 49593987797).

## Tag push (nothing changed)
Run [49595094192](https://github.com/akhil27051999/student-api-platform/actions/runs/49595094192), from pushing tag `ex05` on `main`'s tip `7bc2df3`. A tag on `main`'s tip compares against itself, so there are **zero** changed files: this shows the job passing when nothing changed, not a docs-only change being filtered. It also shows that a single tag push starts a run (pushing 4 tags at once earlier started none).

```text
$ gh api repos/{owner}/{repo}/actions/runs/49595094192/jobs --jq '.jobs[]|{runner_name,steps:[.steps[]|"\(.number) \(.name): \(.conclusion)"]}'
{"runner_name":"akhil-mac","steps":["1 Set up job: success","2 Run actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1: success","3 Detect app changes: success","4 Build image: skipped","5 Unit tests: skipped","6 Lint: skipped","7 Log in to GHCR: skipped","8 Push image: skipped","9 Log out of GHCR: skipped","18 Post Run actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1: success","19 Complete job: success"]}

Detect app changes (log):
changed files since 7bc2df329bc25dfdc796e59646e374ba308e8a26:
No app paths changed: build, test, lint and push skipped.
```
