# Ex 1 / 03: healthcheck

**Proves:** `GET /healthcheck` returns 200 with a JSON body.

Captured 2026-12-06 17:43 IST by Claude (run on Akhil's machine at his request), against `main` @ `0c2d686`. API via `make run` on `localhost:5001`, Postgres 18 in Docker.

**Decision:** the path is unversioned (`/healthcheck`, as one2n words it), not `/api/v1/healthcheck`: it reports process health, not the API contract, so probes and load balancers don't change when `v2` ships. Split into `/healthz` + `/readyz` in B2.

```text
$ curl -i localhost:5001/healthcheck
HTTP/1.1 200 OK
Content-Type: application/json
Content-Length: 16

{"status":"ok"}

```
