# Ex 4 / 02: semver image in the registry

**Proves:** `ghcr.io/akhil27051999/student-api:1.0.0` exists, is publicly pullable, carries a semver tag (no `latest`), and its digest matches the one the CI run in [01-ci-run.md](01-ci-run.md) pushed.

Captured 2026-12-15 by Claude with anonymous registry API calls (no credentials).

```text
$ TOKEN=$(curl -s "https://ghcr.io/token?scope=repository:akhil27051999/student-api:pull" | jq -r .token)

$ curl -s -H "Authorization: Bearer $TOKEN" https://ghcr.io/v2/akhil27051999/student-api/tags/list
{"name":"akhil27051999/student-api","tags":["1.0.0"]}

$ curl -sI -H "Authorization: Bearer $TOKEN" \
    -H 'Accept: application/vnd.oci.image.index.v1+json' \
    https://ghcr.io/v2/akhil27051999/student-api/manifests/1.0.0
HTTP/2 200
content-type: application/vnd.oci.image.index.v1+json
docker-content-digest: sha256:b881aca261228d277425cc1cd4365e10a473fb29cf6d954db13cbe4c9012d03c
```

Digest from CI (run 47666903858, `Push image` step): `sha256:b881aca261228d277425cc1cd4365e10a473fb29cf6d954db13cbe4c9012d03c`. They match.

**Observation:** `VERSION` is fixed at `1.0.0` in the Makefile, and every push to `main` that touches app paths pushes that same tag again. So `1.0.0` is a mutable tag: today it maps to `4537ca7`, but the next app change on `main` will overwrite it, and the registry alone can't tell you which commit a given `1.0.0` was built from. That is the same image→commit traceability gap found in v1 (see JOURNAL 2026-12-06).
