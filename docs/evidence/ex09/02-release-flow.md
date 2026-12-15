# Ex 9 / 02: Merge → CI → tag bump → Argo CD sync → new pods

**Proves:** merging a change to `main` deploys it with no manual step:
1. CI builds and pushes `sha-<commit>`.
2. The `bump-image-tag` job (GitHub App token) opens a PR changing `image.tag`, and the PR auto-merges once `ci` passes.
3. Argo CD syncs the new commit by itself, and new API pods run the new image.

The bump merge doesn't start another release (no loop).

Captured 2026-12-15 (UTC) by Claude (run on Akhil's machine at his request). Argo CD tracked `main` (`make argocd-bootstrap`, re-pointed from the Ex 9 branch right after the merge). The change was PR #18 itself: it touched `ci.yaml` and the `Makefile`, which are app paths, so it produced a new image.

## Timeline (UTC)

| Time | Event | Source |
|---|---|---|
| 20:06:41 | PR #18 squash-merged → `main` at `633722d` | `gh pr merge` |
| 20:06:46 → 20:07:46 | `ci` on `633722d`: build, test, lint, push `sha-633722d` | Actions run, job `ci` |
| 20:07:50 → 20:08:20 | `bump-image-tag`: App token, edit `values.yaml`, push `bot/image-tag`, open PR #19, enable auto-merge | Actions run, job `bump-image-tag` |
| 20:08:07 | PR #19 `release: student-api sha-633722d` opened by `app/student-api-release-bot`, 1 file, +1 −1 | PR #19 |
| 20:08:46 | PR #19 auto-merged after its `ci` check passed → `main` at `f6492c6` | PR #19 |
| 20:08:54 → 20:09:10 | `ci` on `f6492c6`: no app paths changed, nothing built; `bump-image-tag` skipped (no loop) | Actions run |
| 20:12:23 | Argo CD automated sync of `student-api` to `f6492c6` | Application `operationState` |
| 20:12:24 | New ReplicaSet `student-api-976b8db69` (`sha-633722d`) | ReplicaSet `creationTimestamp` |
| 20:12:25, 20:12:36 | New pods started and Ready; old ReplicaSet (`sha-24e61c8`) scaled to 0 | Pod `startTime` |

Merge to running pods took **5 min 55 s**. About 4 of those were spent waiting for Argo CD's Git poll (`timeout.reconciliation: 180s` plus jitter): there's no webhook into a laptop cluster (ADR-0007).

## Captured output

```text
$ gh run view <633722d run> --json jobs   # bump-image-tag steps
  Set up job=success
  App token=success
  Run actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1=success
  Bump image.tag=success
  Open PR with auto-merge=success

$ gh pr view 19 --json files,statusCheckRollup
  file: helm/student-api/values.yaml +1 -1
  check: ci=SUCCESS
  check: bump-image-tag=SKIPPED

$ grep '  tag:' helm/student-api/values.yaml     # on main after the merge
6:  tag: sha-633722d

$ kubectl -n argocd get application student-api -o jsonpath='{.status.sync.revision} {.status.operationState.startedAt} {.status.operationState.operation.initiatedBy}'
f6492c6d9516d721c4472ac266af9caff51c728d 2026-12-15T20:12:23Z {"automated":true}

$ kubectl -n student-api get pods -l app.kubernetes.io/name=student-api -o custom-columns=...
POD                           NODE          STARTED                IMAGE                                           READY
student-api-976b8db69-9cztm   student-api   2026-12-15T20:12:25Z   ghcr.io/akhil27051999/student-api:sha-633722d   true
student-api-976b8db69-pb7kg   student-api   2026-12-15T20:12:36Z   ghcr.io/akhil27051999/student-api:sha-633722d   true
student-api-cc5cbb785-vqn6f   student-api   2026-12-15T18:54:25Z   ghcr.io/akhil27051999/student-api:sha-24e61c8   true   # old pod, terminating

$ kubectl -n student-api get rs -l app.kubernetes.io/name=student-api
RS                      CREATED                REPLICAS   IMAGE
student-api-976b8db69   2026-12-15T20:12:24Z   2          ghcr.io/akhil27051999/student-api:sha-633722d
student-api-cc5cbb785   2026-12-15T18:52:17Z   0          ghcr.io/akhil27051999/student-api:sha-24e61c8

$ make postman-k8s     # against the new image
│                requests │                 9 │                 0 │
│              assertions │                12 │                 0 │
```

## Notes
- Getting the App secrets in took several tries. `gh secret set` / `gh variable set` hadn't run, and only the repo API showing `total_count: 0` caught it. The bump job fails at "App token" if they're missing, so check `gh secret list -R <repo>` before a first release.
- The first `ci` run on PR #18 failed for an unrelated reason: the self-hosted runner lost its connection mid-job (`ConnectionReset`). Every step had passed. After a runner restart the re-run was green.
