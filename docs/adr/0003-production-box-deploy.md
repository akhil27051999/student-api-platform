# ADR-0003: Production box: pull the CI image from GHCR, secrets only on the box, two named API services

- **Status:** Accepted
- **Date:** 2026-12-15
- **Roadmap phase:** one2n Ex 5

## Context
Ex 5 deploys 2 API containers, Postgres and Nginx on a Vagrant VM treated as production. The repo is shared into the VM over VirtFS at `/srv/student-api` (needed for the compose file, Nginx config and Makefile). Three choices had to be made:
1. Where the API image on the box comes from.
2. Where the DB credentials live. The share keeps the Mac's ownership (uid 501), so a `0600` secrets file in the repo is unreadable to the VM's `vagrant` user (uid 1000); the first deploy failed with `permission denied`.
3. How to run two API replicas so the Ex 5 proof (Nginx log showing both serving) is readable.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Image A: pull `ghcr.io/akhil27051999/student-api:<tag>` | Runs the exact image CI built and tested; no build tools or source needed on the box | `1.0.0` is re-pushed on every app change to `main`, so "the tested image" depends on when you pull |
| Image B: build on the box from the synced repo | Always matches the working copy | Production runs untested, uncommitted code; slower deploys; build cache fills the VM disk |
| Secrets A: file only on the box, `/etc/student-api/prod.env`, `root:docker 0640` | Never in Git or the synced folder; readable by the deploy user via the docker group; same shape as a real server | Created by hand on each new box (one command, in README) |
| Secrets B: `deploy/.env.prod` in the repo dir, git-ignored, `chmod 644` | No manual step | Secret sits in the synced working copy, world-readable on the Mac; one `git add -f` from being public |
| Replicas A: two named services `api-1`, `api-2` | Fixed names and IPs; Nginx upstream lists both; log shows which one served | Scaling means editing compose and Nginx |
| Replicas B: one service with `deploy.replicas: 2` | One line to scale | Nginx resolves one DNS name; which replica served is harder to show |

## Decision
We will pull the image from GHCR (Image A), keep the secrets file only on the box at `/etc/student-api/prod.env` with `root:docker 0640` (Secrets A), and run two named API services (Replicas A). Migrations run once in a `migrate` service that both APIs wait for (`service_completed_successfully`), so the replicas never race on a migration.

## Consequences
- Positive: production runs CI's image; no secret in the repo or the share; the Nginx log names the serving replica; deploys are `make deploy`.
- Negative: the mutable `1.0.0` tag means a later pull can bring a different image under the same tag. Fix with immutable tags (commit SHA) before Ex 9, where ArgoCD needs them.
- Negative: the box still mounts the whole working copy (including `venv/` and a dev `.env`). It only uses `deploy/` and the Makefile, but a real server would get a release artifact, not a live share.
- Follow-ups: immutable image tags; `app/config.py` still has default credentials (`password`), against the "no secrets with default values" rule; tune Nginx failover (each request to a stopped replica waits the 2 s connect timeout, see evidence 02).

## Evidence
- `docs/evidence/ex05/01-postman.md`: Postman 9/9 requests, 12/12 assertions on :8080.
- `docs/evidence/ex05/02-nginx-lb.md`: round-robin across both replicas; failover with `api-1` stopped.
- First deploy attempt with the secret in the synced folder: `open /srv/student-api/deploy/.env.prod: permission denied`.
