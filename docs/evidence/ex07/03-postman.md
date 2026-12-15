# Ex 7 / 03: Postman run against the cluster

**Proves:** the committed Postman collection runs green against the API in the cluster: 9 requests, 12 assertions, 0 failures, and it re-runs cleanly (run twice in a row).

Captured 2026-12-15 by Claude (run on Akhil's machine at his request) on branch `feat/ex07-k8s-manifests`, cluster from Ex 6 (`make cluster-up`), stack from `make k8s-deploy`. Commands run as `kubectl --context student-api` with the project kubeconfig. The Service is `ClusterIP`; `make postman-k8s` port-forwards `localhost:8081` to `svc/student-api` for the run. A port-forward pins to one pod, so this run doesn't exercise load balancing between the replicas (Ex 5 showed that for Nginx).

```text
$ make postman-k8s
newman

Student API

→ getHealth
  GET http://127.0.0.1:8081/healthcheck [200 OK, 161B, 63ms]
  ✓  status 200

→ createStudent
  POST http://127.0.0.1:8081/api/v1/students [201 CREATED, 199B, 68ms]
  ✓  status 201

→ createStudent duplicate email -> 409
  POST http://127.0.0.1:8081/api/v1/students [409 CONFLICT, 184B, 13ms]
  ✓  status 409
  ✓  JSON body

→ createStudent bad gpa -> 400
  POST http://127.0.0.1:8081/api/v1/students [400 BAD REQUEST, 236B, 8ms]
  ✓  status 400
  ✓  JSON body

→ listStudents
  GET http://127.0.0.1:8081/api/v1/students [200 OK, 338B, 49ms]
  ✓  status 200

→ getStudent
  GET http://127.0.0.1:8081/api/v1/students/4 [200 OK, 240B, 13ms]
  ✓  status 200

→ updateStudent
  PUT http://127.0.0.1:8081/api/v1/students/4 [200 OK, 189B, 12ms]
  ✓  status 200

→ deleteStudent
  DELETE http://127.0.0.1:8081/api/v1/students/4 [200 OK, 189B, 30ms]
  ✓  status 200

→ getStudent after delete -> 404
  GET http://127.0.0.1:8081/api/v1/students/4 [404 NOT FOUND, 174B, 12ms]
  ✓  status 404
  ✓  JSON body

┌─────────────────────────┬──────────────────┬──────────────────┐
│                         │         executed │           failed │
├─────────────────────────┼──────────────────┼──────────────────┤
│              iterations │                1 │                0 │
├─────────────────────────┼──────────────────┼──────────────────┤
│                requests │                9 │                0 │
├─────────────────────────┼──────────────────┼──────────────────┤
│            test-scripts │                9 │                0 │
├─────────────────────────┼──────────────────┼──────────────────┤
│      prerequest-scripts │                1 │                0 │
├─────────────────────────┼──────────────────┼──────────────────┤
│              assertions │               12 │                0 │
├─────────────────────────┴──────────────────┴──────────────────┤
│ total run duration: 382ms                                     │
├───────────────────────────────────────────────────────────────┤
│ total data received: 577B (approx)                            │
├───────────────────────────────────────────────────────────────┤
│ average response time: 29ms [min: 8ms, max: 68ms, s.d.: 22ms] │
└───────────────────────────────────────────────────────────────┘
```

## Finding: the API breaks for one request per connection after a Postgres restart
An earlier run, right after `postgres-0` was restarted (applying the init-container fix), failed: the first `createStudent` returned **500**, and the requests depending on its ID failed after it.
```text
→ createStudent
  POST http://127.0.0.1:8081/api/v1/students [500 INTERNAL SERVER ERROR, 438B, 47ms]
  1. status 201
```
API log for that request:
```text
2026-12-15 18:11:00,516 ERROR app Exception on /api/v1/students [POST]
psycopg.errors.AdminShutdown: terminating connection due to administrator command
```
Cause: SQLAlchemy keeps pooled connections and the app doesn't check them before use (`pool_pre_ping` is off), so each connection killed by the Postgres restart fails one request. The run above was taken after `kubectl rollout restart deploy/student-api` (fresh connections). The fix is an app change (`SQLALCHEMY_ENGINE_OPTIONS = {"pool_pre_ping": True}`), tracked as a follow-up because it needs a new image; it affects the Ex 3 and Ex 5 stacks too.

## Follow-up: fixed in PR #15, verified on the cluster (2026-12-15)
`pool_pre_ping` enabled in `app/config.py` (PR #15, image `sha-24e61c8`); the manifests now pin that image. Same test on the cluster: warm up both replicas, delete `postgres-0`, wait for Ready, then 10 requests through the Service from a pod inside the cluster:
```text
# API image: ghcr.io/akhil27051999/student-api:sha-24e61c8
# warm-up: 10 requests through the Service (both replicas, open pooled connections)
    10 200
$ kubectl -n student-api delete pod postgres-0
pod "postgres-0" deleted from student-api namespace
pod/postgres-0 condition met
# after the Postgres restart: 10 requests through the Service (status code counts)
     9 200
     1 500
$ kubectl -n student-api logs -l app.kubernetes.io/name=student-api --since=3m | grep -c AdminShutdown
0
```
No more `AdminShutdown`: dead pooled connections are detected and replaced. The one remaining 500 is a different error, `connection refused` to the Postgres Service IP at 18:22:03.93, under a second after `postgres-0` turned Ready (18:22:03): the Service wasn't routing to the new pod yet. That's a short real outage of the DB right after a restart, and the API answers it with 500 rather than retrying or returning 503. Handling DB unavailability gracefully is a Part B (B6) item, not a pooling bug.
