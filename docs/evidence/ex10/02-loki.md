# Ex 10 / 02: Only the API's logs reach Loki, and Grafana can query them

**Proves:** Alloy ships the student-api pods' logs to Loki and nothing else. Loki has no stream from any other namespace, including Postgres, Vault, Argo CD and the observability stack itself. The API's request and application log lines from a Postman run can be queried through Grafana's Loki data source, the same path that Grafana Explore uses.

Captured 2026-12-21 (UTC) by Claude (run on Akhil's machine at Akhil's request) on branch `feat/ex10-observability`, commit `5fec1bc`. Same cluster as [01-targets.md](01-targets.md).

Every query below goes through Grafana (`/api/datasources/proxy/uid/loki/...`), not directly to Loki, so it also shows that the data source works. Text instead of an Explore screenshot: the query is the same and the output is searchable.

## How the filter works

`helm/values/alloy.yaml`: Alloy is a DaemonSet on the `application` node only. It discovers pods in namespace `student-api` with label `app.kubernetes.io/name=student-api` on its own node, and tails only their kubelet log files. Postgres runs in the same namespace but has a different label, so Alloy never reads it.

## Only one namespace and one app in Loki

```text
$ make grafana-ui &      # port-forward :3000, admin login from Vault via ESO (not shown)
$ curl -s -u $ADMIN -G localhost:3000/api/datasources/proxy/uid/loki/loki/api/v1/<endpoint> ...
$ label values: namespace
["student-api"]
$ label values: app
["student-api"]
$ label values: container
["api","migrate","wait-for-db"]

$ logql: sum by (namespace, pod) (count_over_time({namespace=~".+"}[24h]))
student-api  student-api-976b8db69-9cztm  125
student-api  student-api-976b8db69-pb7kg  112
```

The only value of `namespace` and of `app` is `student-api`. The `container` label values are the API container (`api`) and its two init containers (`wait-for-db` and `migrate`, `helm/student-api/templates/deployment.yaml`), which all belong to the same pods. Over the last 24 hours, the only streams are the two API pods. Line counts are low because the cluster had been stopped and was started at about 19:53Z, roughly 8 minutes before this capture.

## Real API traffic, end to end

Traffic came from the Ex 1 Postman collection run against the cluster:

```text
$ make postman-k8s      # started 2026-12-21T20:01:23Z
┌─────────────────────────┬───────────────────┬───────────────────┐
│                         │          executed │            failed │
├─────────────────────────┼───────────────────┼───────────────────┤
│              iterations │                 1 │                 0 │
├─────────────────────────┼───────────────────┼───────────────────┤
│                requests │                 9 │                 0 │
├─────────────────────────┼───────────────────┼───────────────────┤
│            test-scripts │                 9 │                 0 │
├─────────────────────────┼───────────────────┼───────────────────┤
│      prerequest-scripts │                 1 │                 0 │
├─────────────────────────┼───────────────────┼───────────────────┤
│              assertions │                12 │                 0 │
├─────────────────────────┴───────────────────┴───────────────────┤
│ total run duration: 576ms                                       │
├─────────────────────────────────────────────────────────────────┤
│ total data received: 482B (approx)                              │
├─────────────────────────────────────────────────────────────────┤
```

Then the logs for that window, with Kubernetes probe lines filtered out:

```text
$ logql: {app="student-api"} != "kube-probe"   (from 2026-12-21T20:00:53Z, Postman run)
student-api-976b8db69-9cztm  10.244.135.125 - - [21/Dec/2026:20:01:20 +0000] "GET /healthcheck HTTP/1.1" 200 16 "-" "Blackbox-Exporter/0.30.0"
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:24 +0000] "GET /healthcheck HTTP/1.1" 200 16 "-" "curl/8.7.1"
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "GET /healthcheck HTTP/1.1" 200 16 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-9cztm  2026-12-21 20:01:27,418 INFO app student created id=9
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "POST /api/v1/students HTTP/1.1" 201 49 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-9cztm  2026-12-21 20:01:27,461 WARNING app create rejected: duplicate email
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "POST /api/v1/students HTTP/1.1" 409 33 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-9cztm  2026-12-21 20:01:27,505 WARNING app create rejected: ['gpa must be a number between 0 and 10']
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "POST /api/v1/students HTTP/1.1" 400 82 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "GET /api/v1/students HTTP/1.1" 200 97 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "GET /api/v1/students/9 HTTP/1.1" 200 95 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-9cztm  2026-12-21 20:01:27,681 INFO app student updated id=9
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "PUT /api/v1/students/9 HTTP/1.1" 200 44 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-9cztm  2026-12-21 20:01:27,712 INFO app student deleted id=9
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "DELETE /api/v1/students/9 HTTP/1.1" 200 44 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-9cztm  127.0.0.1 - - [21/Dec/2026:20:01:27 +0000] "GET /api/v1/students/9 HTTP/1.1" 404 22 "-" "PostmanRuntime/7.39.1"
student-api-976b8db69-pb7kg  10.244.135.125 - - [21/Dec/2026:20:01:50 +0000] "GET /healthcheck HTTP/1.1" 200 16 "-" "Blackbox-Exporter/0.30.0"
```

Every Postman request shows up in Loki within seconds. That includes the access-log line with its status code (201, 409, 400, 200, 404) and the API's own INFO and WARNING lines (`student created id=9`, `create rejected: duplicate email`, ...). The `stage.docker` step in Alloy strips Minikube's Docker JSON wrapper, so lines arrive as the API wrote them. All Postman requests went to one pod because `kubectl port-forward` to a Service picks a single pod. The Blackbox probes reached both pods.
