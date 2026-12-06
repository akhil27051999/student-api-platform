# Ex 2 / 01: v2 image vs v1

**Proves:** the v2 image is smaller than v1's, runs as non-root, ships no test or DB-client tools, has 93% fewer HIGH CVEs, and serves the API when run through `make docker-run`.

Captured 2026-12-06 18:41 IST by Claude (run on Akhil's machine at his request), from branch `feat/ex02-container` @ `4fa6bfe`. Image `student-api:1.0.0`, id `sha256:8ba0941c4102…`. Docker via Colima. v1 numbers from [v1-baseline/](../v1-baseline/).

## Summary
| | v1 `akhilthyadi/flask-app:d592f0d` | v2 `student-api:1.0.0` |
|---|---|---|
| Base | `python:3.10-alpine` | `python:3.14-alpine` (ADR-0001) |
| Compressed size | 49.6 MB (49,647,617 B) | **35.4 MB** (35,448,298 B), −29% |
| User | none set → `uid=0(root)` | **`10001:10001` → `uid=10001(app)`** |
| pytest in runtime | yes (8.4.1 + plugins) | **no** |
| `pg_isready` / `psql` | yes (`postgresql18-client`) | **no** |
| Stray venv in image | yes (`/api/app/venv`, py3.14) | **no** (`/srv` = `app`, `migrations`) |
| Server | `gunicorn app.wsgi:app` | gunicorn, 2 workers, access log to stdout, control socket off |
| HIGH / CRITICAL CVEs | 171 / 0 | **12 / 0** |

## Image
```text
$ docker image ls student-api:1.0.0
IMAGE               ID             DISK USAGE   CONTENT SIZE   EXTRA
student-api:1.0.0   8ba0941c4102        152MB         35.4MB   U    

$ docker image inspect student-api:1.0.0 --format '{{.Id}} {{.Size}} {{.Config.User}}'
sha256:8ba0941c4102555d2c6ff59b83a4c8811512e96de60ec7196bda6c61ac6e108c 35448298 10001:10001

$ docker image inspect student-api:1.0.0 --format '{{.Config.Entrypoint}} {{.Config.Cmd}}'
[] [gunicorn --bind 0.0.0.0:5000 --workers 2 --access-logfile - --no-control-socket app.wsgi:app]
```

## User
```text
$ docker run --rm student-api:1.0.0 id
uid=10001(app) gid=10001(app) groups=10001(app)
```

## Packages in the app venv (pip is removed from the venv, so `pip list` would show the base image's packages instead)
```text
$ docker run --rm student-api:1.0.0 python -c "import importlib.metadata as m; print(sorted(d.metadata['Name'] for d in m.distributions()))"
['Flask', 'Flask-Migrate', 'Flask-SQLAlchemy', 'Jinja2', 'Mako', 'MarkupSafe', 'SQLAlchemy', 'Werkzeug', 'alembic', 'blinker', 'click', 'gunicorn', 'itsdangerous', 'packaging', 'prometheus_client', 'prometheus_flask_exporter', 'psycopg', 'psycopg-binary', 'python-dotenv', 'typing_extensions']

$ docker run --rm student-api:1.0.0 sh -c 'which pg_isready psql; ls /srv'
app
migrations
```
`which pg_isready psql` printed nothing: neither binary exists.

## CVEs
```text
$ trivy --version
Version: 0.77.0
Vulnerability DB:
  Version: 2
  UpdatedAt: 2026-12-05 19:07:50.970129189 +0000 UTC

$ trivy image -q --severity HIGH,CRITICAL student-api:1.0.0   (summarised)
student-api:1.0.0 (alpine 3.24.4)   Total: 7 (HIGH: 7, CRITICAL: 0)
  busybox, busybox-binsh, ssl_client 1.37.0-r31   CVE-2026-140044   fixed 1.37.0-r32
  libcrypto3, libssl3 3.5.9-r0                    CVE-2026-107494   fixed 3.5.10-r0
  libcrypto3, libssl3 3.5.9-r0                    CVE-2026-124709   fixed 3.5.9-r2
Python (python-pkg)                 Total: 5 (HIGH: 5, CRITICAL: 0)
  msgpack 1.1.2       CVE-2026-114613, GHSA-6v7p-g79w-8964   fixed 1.2.3 / 1.2.1
  setuptools 70.3.0   CVE-2025-47273                         fixed 78.1.1
  urllib3 2.7.0       CVE-2026-97687, CVE-2026-97689         fixed 2.8.0
```
- None of the 5 Python findings is an app dependency (compare the package list above). The bare `python:3.14-alpine` base shows the same 5 (ADR-0001), so they come from the base image's own Python packages.
- Every finding has a fixed version. Follow-ups: rebuild when the base image is patched (pin by digest in Ex 4 CI so updates are deliberate); consider removing the base image's own pip from the runtime stage.

## Running it
```text
$ make docker-run
docker run -d --name student-api --network student-network --env-file .env \
		-e POSTGRES_HOST=student_postgres_container -p 5001:5000 student-api:1.0.0
bdaae982b2543409171e3f9104c1378dac7751abea23b9ae96ef3207a5f53959
API: http://localhost:5001

$ curl -i localhost:5001/healthcheck
HTTP/1.1 200 OK
Server: gunicorn
Content-Type: application/json
Content-Length: 21

{
  "status": "ok"
}

$ docker exec student-api id
uid=10001(app) gid=10001(app) groups=10001(app)

$ docker logs student-api 2>&1 | tail -5
[2026-12-06 13:11:54 +0000] [7] [INFO] Booting worker with pid: 7
[2026-12-06 13:11:54 +0000] [8] [INFO] Booting worker with pid: 8
2026-12-06 13:11:55,119 INFO app Student Management API started
2026-12-06 13:11:55,135 INFO app Student Management API started
172.20.0.1 - - [06/Dec/2026:13:11:55 +0000] "GET /healthcheck HTTP/1.1" 200 21 "-" "curl/8.7.1"
```
