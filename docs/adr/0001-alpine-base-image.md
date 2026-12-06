# ADR-0001: Use python:3.14-alpine as the runtime base image

- **Status:** Accepted
- **Date:** 2026-12-06
- **Roadmap phase:** Ex 2

## Context
one2n Ex 2 asks for a multi-stage image with a "small size footprint". The v1 image
(`akhilthyadi/flask-app:d592f0d`, `python:3.10-alpine`) was 49.6 MB compressed, ran as
root, shipped pytest and `postgresql-client`, and had 171 HIGH CVEs
(docs/evidence/v1-baseline/). v2 changes the build (venv in a build stage, runtime deps
only, non-root, allowlist `.dockerignore`), so the base image is the remaining big lever.
All runtime dependencies are pure Python except `psycopg[binary]`, which ships wheels for
both glibc (manylinux) and musl (musllinux) on Python 3.14.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| A: `python:3.14-slim` (Debian, glibc) | Widest wheel support; glibc behaviour most libraries are tested on; familiar debug tools (`apt`) | 65.2 MB compressed: 31% larger than v1 |
| B: `python:3.14-alpine` (musl) | 39.4 MB; 35.4 MB with pip removed from the venv; smaller OS package set to patch | musl ≠ glibc: some packages ship no musl wheel and would need a compiler; musl's DNS resolver and malloc behave differently from glibc |
| C: distroless / static | Smallest attack surface, no shell | No shell to debug with; Python distroless images lag CPython releases; more build complexity than Ex 2 needs |

## Decision
We will use `python:3.14-alpine` for both stages, with dependencies in a venv built in
the build stage and pip removed from that venv. Python is pinned to 3.14 because that is
the version the unit tests run on; the image must run the same interpreter as the tests.

## Consequences
- Positive: 35.4 MB vs v1's 49.6 MB (−29%) and vs slim's 65.2 MB (−46%); faster pulls
  on every node and in CI; fewer OS packages to patch.
- Negative: if a future dependency has no musllinux wheel, the build stage must install
  a compiler (`build-base`) or we revisit this ADR. musl resolver differences could
  show up as DNS issues in Kubernetes; a DNS failure in Ex 6–9 must rule this out first.
- Follow-ups: pin the base image by digest (Ex 4 CI); add the CVE count for slim to the
  evidence below; revisit distroless in B5 (security policy).

## Evidence
Measured 2026-12-06 with `docker image inspect --format '{{.Size}}'` (compressed size, 1 MB = 1,000,000 bytes):

| Image | Size |
|---|---|
| v1 `akhilthyadi/flask-app:d592f0d` | 49.6 MB |
| v2 `3.14-slim` | 65.2 MB |
| v2 `3.14-alpine` | 39.4 MB |
| v2 `3.14-alpine`, pip removed (shipped as `student-api:1.0.0`) | 35.4 MB |

Trivy 0.77.0 (DB 2026-12-05), HIGH/CRITICAL, base images only: `python:3.14-slim` 54 OS + 5 Python;
`python:3.14-alpine` 7 OS + 5 Python. The 5 Python findings are in the base image's own packages,
not in app dependencies. Shipped image `student-api:1.0.0`: 7 OS + 5 Python = 12/0. v1: 171/0.