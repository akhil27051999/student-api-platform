# Ex 8 / 02: Postman run against the Helm-deployed stack, plus a Postgres restart

**Proves:** the committed Postman collection runs green against the API deployed by Helm (9 requests, 12 assertions, 0 failures), and the API keeps answering after CloudNativePG recreates the Postgres pod.

Captured 2026-12-16 by Claude (run on Akhil's machine at his request) on branch `feat/ex08-helm`, stack from `make helm-deploy`. `make postman-k8s` port-forwards `localhost:8081` to `svc/student-api`; a port-forward pins to one pod, so this doesn't exercise load balancing between the replicas.

```text
$ make postman-k8s
newman

Student API

→ getHealth
  GET http://127.0.0.1:8081/healthcheck [200 OK, 161B, 43ms]
  ✓  status 200

→ createStudent
  POST http://127.0.0.1:8081/api/v1/students [201 CREATED, 199B, 82ms]
  ✓  status 201

→ createStudent duplicate email -> 409
  POST http://127.0.0.1:8081/api/v1/students [409 CONFLICT, 184B, 71ms]
  ✓  status 409
  ✓  JSON body

→ createStudent bad gpa -> 400
  POST http://127.0.0.1:8081/api/v1/students [400 BAD REQUEST, 236B, 10ms]
  ✓  status 400
  ✓  JSON body

→ listStudents
  GET http://127.0.0.1:8081/api/v1/students [200 OK, 242B, 16ms]
  ✓  status 200

→ getStudent
  GET http://127.0.0.1:8081/api/v1/students/1 [200 OK, 240B, 13ms]
  ✓  status 200

→ updateStudent
  PUT http://127.0.0.1:8081/api/v1/students/1 [200 OK, 189B, 14ms]
  ✓  status 200

→ deleteStudent
  DELETE http://127.0.0.1:8081/api/v1/students/1 [200 OK, 189B, 12ms]
  ✓  status 200

→ getStudent after delete -> 404
  GET http://127.0.0.1:8081/api/v1/students/1 [404 NOT FOUND, 174B, 14ms]
  ✓  status 404
  ✓  JSON body

┌─────────────────────────┬───────────────────┬──────────────────┐
│                         │          executed │           failed │
├─────────────────────────┼───────────────────┼──────────────────┤
│              iterations │                 1 │                0 │
├─────────────────────────┼───────────────────┼──────────────────┤
│                requests │                 9 │                0 │
├─────────────────────────┼───────────────────┼──────────────────┤
│            test-scripts │                 9 │                0 │
├─────────────────────────┼───────────────────┼──────────────────┤
│      prerequest-scripts │                 1 │                0 │
├─────────────────────────┼───────────────────┼──────────────────┤
│              assertions │                12 │                0 │
├─────────────────────────┴───────────────────┴──────────────────┤
│ total run duration: 391ms                                      │
├────────────────────────────────────────────────────────────────┤
│ total data received: 482B (approx)                             │
├────────────────────────────────────────────────────────────────┤
│ average response time: 30ms [min: 10ms, max: 82ms, s.d.: 26ms] │
└────────────────────────────────────────────────────────────────┘
```

## Postgres pod restart

The Ex 7 check (evidence [ex07/03](../ex07/03-postman.md)) found 1 in 10 requests returning 500 with `connection refused` in the second after Postgres turned Ready. Same check here, against the CloudNativePG pod:

```text
$ kubectl -n student-api delete pod postgres-cluster-1 --wait=false
pod "postgres-cluster-1" deleted from student-api namespace
$ kubectl -n student-api wait cluster.postgresql.cnpg.io/postgres-cluster --for=condition=Ready --timeout=180s
cluster.postgresql.cnpg.io/postgres-cluster condition met
ready after 13s
$ for i in $(seq 1 10); do curl -s -o /dev/null -w '%{http_code} ' localhost:8082/api/v1/students; done
200 200 200 200 200 200 200 200 200 200
$ kubectl -n student-api logs deploy/student-api --since=3m | grep -ciE 'error|OperationalError'
0
```

10 of 10 returned 200; the API pods didn't restart (`RESTARTS 0`) and logged no DB errors. The new pod came back on the same node (`student-api-m02`) with the same PVC.

**Limit of this check:** it's one run, and the requests started after the cluster reported Ready. It doesn't show the Ex 7 race is gone; CloudNativePG's readiness may simply be stricter than the old `pg_isready` probe. The B6 failure-testing item keeps a proper test (requests in flight during the restart).
