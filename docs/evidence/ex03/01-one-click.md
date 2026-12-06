# Ex 3 / 01: fresh clone → one command → API answers

**Proves:** on a clean checkout (no `.env`, no venv, no DB volume), `./scripts/install-prereqs.sh` and then a single `make run` bring up Postgres → migrations → API in that order, and the API serves requests. A second `make run` is safe and keeps the data.

Captured 2026-12-06 19:13 IST by Claude (run on Akhil's machine at his request). Clone of branch `feat/ex03-compose` @ `9f3d252`, taken from the local repo because the branch was not pushed yet; the clone contains only committed files. The old stack and its DB volume were removed first (`make down`). Docker 29.7.2, Compose v5.1.1, Colima.

**Limits of this run**
- Tools were already installed, so the script only shows its "already installed" path. Its install path is untested here (Ubuntu gets exercised in Ex 5).
- Docker's layer cache was warm, so the 16 s first run is not a cold-build time. BuildKit output trimmed for length.

## First run on the fresh clone
```text
$ git clone --branch feat/ex03-compose /Users/akhilthyadi/Desktop/student-api-platform student-api-platform
$ git log --oneline -1
9f3d252 docs: README quick start and make target order for the compose stack
$ ls -a
. .. .dockerignore .env.example .git .gitignore Dockerfile Makefile README.md app docker-compose.yaml docs migrations openapi.yaml postman requirements-dev.txt requirements.txt scripts tests 

$ ./scripts/install-prereqs.sh
==> brew: already installed
==> git: already installed
==> curl: already installed
==> make: already installed
==> docker + compose: already installed
==> ready: Docker version 29.7.2, build a7dcaa6fdb | Docker Compose version v5.1.1

$ time make run
cp .env.example .env
.env created from .env.example
VERSION=1.0.0 docker compose up -d --wait db
 Network student-api_default Creating 
 Network student-api_default Created 
 Volume student-api_pgdata Creating 
 Volume student-api_pgdata Created 
 Container student-api-db-1 Creating 
 Container student-api-db-1 Created 
 Container student-api-db-1 Starting 
 Container student-api-db-1 Started 
 Container student-api-db-1 Waiting 
 Container student-api-db-1 Healthy 
VERSION=1.0.0 docker compose build api
 Image student-api:1.0.0 Building 
 Image student-api:1.0.0 Building 
#1 [internal] load local bake definitions
#1 reading from stdin 1.05kB done
#2 [internal] load build definition from Dockerfile
#3 ...
#4 [auth] docker/dockerfile:pull token for registry-1.docker.io
#3 DONE 1.8s
#5 docker-image://docker.io/docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
#6 [internal] load metadata for docker.io/library/python:3.14-alpine
#6 ...
#7 [auth] library/python:pull token for registry-1.docker.io
#6 [internal] load metadata for docker.io/library/python:3.14-alpine
#6 DONE 1.4s
#8 [internal] load .dockerignore
#9 [internal] load build context
#10 [build 1/5] FROM docker.io/library/python:3.14-alpine@sha256:5862d971d1f0ae26b258cefa4e893556b1d3aba81bd2ff30888704ad378bab67
#11 [build 2/5] RUN python -m venv /opt/venv
#12 [build 3/5] WORKDIR /build
#13 [build 5/5] RUN pip install --no-cache-dir -r requirements.txt     && pip uninstall -y pip
#14 [runtime 2/6] RUN addgroup -S -g 10001 app     && adduser -S -D -H -u 10001 -G app -s /sbin/nologin app
#15 [runtime 3/6] WORKDIR /srv
#16 [build 4/5] COPY requirements.txt .
#17 [runtime 4/6] COPY --from=build /opt/venv /opt/venv
#18 [runtime 5/6] COPY app/ app/
#19 [runtime 6/6] COPY migrations/ migrations/
#20 exporting to image
#20 exporting layers 0.0s done
#20 exporting manifest sha256:9349b1a3c99a8e6b6703b30eabda6f2dca814372822c2b76cfb1f7c213e387a4 done
#20 exporting config sha256:7e39b607c3a9f3f56b3357369134b989512f81beb22154b4193001f1436128bc done
#20 exporting attestation manifest sha256:6681ac92c96e31617c53bfddac6eaa626268ab29338ace621acf30b32212ab7d done
#20 exporting manifest list sha256:7a45ce2b8a43dd6992e5ab749cfb59dfd6f434e54ffd1c89d7e5fd856be3d958 done
#20 naming to docker.io/library/student-api:1.0.0 done
#20 unpacking to docker.io/library/student-api:1.0.0 0.0s done
#21 resolving provenance for metadata file
 Image student-api:1.0.0 Built 
VERSION=1.0.0 docker compose run --rm migrate
 Container student-api-db-1 Running 
 Container student-api-db-1 Waiting 
 Container student-api-db-1 Healthy 
 Container student-api-migrate-run-71cb675c129b Creating 
 Container student-api-migrate-run-71cb675c129b Created 
2026-12-06 13:43:29,288 INFO app Student Management API started
INFO  [alembic.runtime.migration] Context impl PostgresqlImpl.
INFO  [alembic.runtime.migration] Will assume transactional DDL.
INFO  [alembic.runtime.migration] Running upgrade  -> a1db38248460, create students table
VERSION=1.0.0 docker compose up -d api
 Container student-api-db-1 Running 
 Container student-api-migrate-1 Creating 
 Container student-api-migrate-1 Created 
 Container student-api-api-1 Creating 
 Container student-api-api-1 Created 
 Container student-api-db-1 Waiting 
 Container student-api-db-1 Healthy 
 Container student-api-migrate-1 Starting 
 Container student-api-migrate-1 Started 
 Container student-api-migrate-1 Waiting 
 Container student-api-migrate-1 Exited 
 Container student-api-api-1 Starting 
 Container student-api-api-1 Started 
API ready: http://localhost:5001
(wall time: 16 s)
```

## Stack state, API calls, second run
```text
$ make ps
NAME                    IMAGE                COMMAND                  SERVICE   CREATED          STATUS                     PORTS
student-api-api-1       student-api:1.0.0    "gunicorn --bind 0.0…"   api       10 seconds ago   Up 7 seconds               127.0.0.1:5001->5000/tcp
student-api-db-1        postgres:18-alpine   "docker-entrypoint.s…"   db        22 seconds ago   Up 22 seconds (healthy)    5432/tcp
student-api-migrate-1   student-api:1.0.0    "flask --app app db …"   migrate   10 seconds ago   Exited (0) 7 seconds ago   

$ curl -i localhost:5001/healthcheck
HTTP/1.1 200 OK
Server: gunicorn
Content-Type: application/json
Content-Length: 16

{"status":"ok"}

$ curl -s -X POST localhost:5001/api/v1/students -H 'Content-Type: application/json' -d '{"name":"Fresh Clone","domain":"CS","gpa":8,"email":"fresh@example.com"}'
{"id":1,"message":"Student added successfully!"}

$ curl -s localhost:5001/api/v1/students
[{"domain":"CS","email":"fresh@example.com","gpa":8.0,"id":1,"name":"Fresh Clone"}]


$ time make run   # second run: everything already up
VERSION=1.0.0 docker compose up -d --wait db
 Container student-api-db-1 Running 
 Container student-api-db-1 Waiting 
 Container student-api-db-1 Healthy 
VERSION=1.0.0 docker compose build api
 Image student-api:1.0.0 Building 
 Image student-api:1.0.0 Building 
 Image student-api:1.0.0 Built 
VERSION=1.0.0 docker compose run --rm migrate
 Container student-api-db-1 Running 
 Container student-api-db-1 Waiting 
 Container student-api-db-1 Healthy 
 Container student-api-migrate-run-e8110cd21272 Creating 
 Container student-api-migrate-run-e8110cd21272 Created 
2026-12-06 13:43:44,303 INFO app Student Management API started
INFO  [alembic.runtime.migration] Context impl PostgresqlImpl.
INFO  [alembic.runtime.migration] Will assume transactional DDL.
VERSION=1.0.0 docker compose up -d api
 Container student-api-db-1 Running 
 Container student-api-migrate-1 Recreate 
 Container student-api-migrate-1 Recreated 
 Container student-api-api-1 Recreate 
 Container student-api-api-1 Recreated 
 Container student-api-db-1 Waiting 
 Container student-api-db-1 Healthy 
 Container student-api-migrate-1 Starting 
 Container student-api-migrate-1 Started 
 Container student-api-migrate-1 Waiting 
 Container student-api-migrate-1 Exited 
 Container student-api-api-1 Starting 
 Container student-api-api-1 Started 
API ready: http://localhost:5001
(wall time: 9 s)

$ curl -s localhost:5001/api/v1/students   # data survived the second run
[{"domain":"CS","email":"fresh@example.com","gpa":8.0,"id":1,"name":"Fresh Clone"}]
```

**Observation:** the second run shows `Recreate` for `migrate` and `api`, so the API restarts briefly even when nothing changed. [Likely] cause: each `docker compose build` produces a new image ID (BuildKit attestations change per build), so Compose sees a "new" image. Data is unaffected (same volume). Follow-up: skip the rebuild when the image exists, or build without provenance attestations.

## Cleanup
```text
$ make down
 Container student-api-api-1 Stopping 
 Container student-api-api-1 Stopped 
 Container student-api-api-1 Removing 
 Container student-api-api-1 Removed 
 Container student-api-migrate-1 Stopping 
 Container student-api-migrate-1 Stopped 
 Container student-api-migrate-1 Removing 
 Container student-api-migrate-1 Removed 
 Container student-api-db-1 Stopping 
 Container student-api-db-1 Stopped 
 Container student-api-db-1 Removing 
 Container student-api-db-1 Removed 
 Volume student-api_pgdata Removing 
 Network student-api_default Removing 
 Volume student-api_pgdata Removed 
 Network student-api_default Removed 
```
