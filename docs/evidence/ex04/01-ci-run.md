# Ex 4 / 01: green CI run on the self-hosted runner

**Proves:** the merge of PR #8 to `main` ran the whole pipeline on the self-hosted runner `akhil-mac`: build → test → lint → GHCR login → push → logout, each step a `make` target, all green.

Captured 2026-12-15 by Claude from the GitHub API and job log of run [47666903858](https://github.com/akhil27051999/student-api-platform/actions/runs/47666903858) (2026-12-06, commit `4537ca7`). Log lines trimmed to the relevant output; timestamps are UTC.

**Limits of this run**
- Path filtering is configured (`on.push.paths` in `.github/workflows/ci.yaml`) but no docs-only push has happened since the workflow landed, so "doesn't run on unrelated changes" is not demonstrated here.
- `Layer already exists` on most layers: an image with shared layers had already been pushed before this run.

## Run and job
```text
$ gh run view 47666903858
✓ main CI · 47666903858
Triggered via push about 8 days ago

JOBS
✓ ci in 6m0s (ID 146138906818)

$ gh api repos/{owner}/{repo}/actions/runs/47666903858/jobs \
    --jq '.jobs[]|{name,runner_name,labels,started_at,completed_at,steps:[.steps[]|"\(.number) \(.name): \(.conclusion)"]}'
{
  "name": "ci",
  "runner_name": "akhil-mac",
  "labels": ["self-hosted", "student-api"],
  "started_at": "2026-12-06T15:32:41Z",
  "completed_at": "2026-12-06T15:38:41Z",
  "steps": [
    "1 Set up job: success",
    "2 Run actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1: success",
    "3 Build image: success",
    "4 Unit tests: success",
    "5 Lint: success",
    "6 Log in to GHCR: success",
    "7 Push image: success",
    "8 Log out of GHCR: success",
    "16 Post Run actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1: success",
    "17 Complete job: success"
  ]
}

$ gh api repos/{owner}/{repo}/actions/runners --jq '.runners[]|{name,os,labels:[.labels[].name]}'
{"labels":["self-hosted","macOS","ARM64","student-api"],"name":"akhil-mac","os":"macOS"}
```

## Job log (trimmed)
```text
Set up job      15:32:43Z Runner name: 'akhil-mac'
Set up job      15:32:43Z Machine name: 'Akhils-MacBook-Air'
Unit tests      15:33:02Z venv/bin/python -m pytest tests/unit -q
Unit tests      15:33:08Z .............                                   [100%]
Unit tests      15:33:08Z 13 passed in 0.11s
Lint            15:33:08Z venv/bin/ruff check app tests migrations
Lint            15:33:09Z All checks passed!
Lint            15:33:09Z docker run --rm -i hadolint/hadolint:v2.15.1 < Dockerfile
Log in to GHCR  15:33:09Z   REGISTRY_USER: akhil27051999
Log in to GHCR  15:33:09Z   REGISTRY_TOKEN: ***
Log in to GHCR  15:33:11Z Login Succeeded
Push image      15:33:13Z docker tag student-api:1.0.0 ghcr.io/akhil27051999/student-api:1.0.0
Push image      15:33:13Z docker push ghcr.io/akhil27051999/student-api:1.0.0
Push image      15:33:16Z d3bfc80ba258: Pushed
Push image      15:36:29Z 40028eda5c69: Pushed
Push image      15:37:38Z ec2be151990c: Pushed
Push image      15:37:41Z 1.0.0: digest: sha256:b881aca261228d277425cc1cd4365e10a473fb29cf6d954db13cbe4c9012d03c size: 856
Log out of GHCR 15:37:41Z Removing login credentials for ghcr.io
```

**Observation:** the push took ~4.5 of the job's 6 minutes (3 new layers over a home uplink). Build, test and lint together took under 30 s.
