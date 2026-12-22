# Ex 11 / 06: API faults: DB down, table lock and load fire APIErrorRateHigh, APILatencyHigh (×3) and APIRequestRateHigh

**Proves:**
- **#22 works on the cluster:** with image `sha-56b3fb2`, `/metrics` sums both gunicorn workers. Counter resets in 10 minutes went from 3–5 per pod (old image) to 0, and route labels are now `url_rule`.
- **Each API alert fires on a real fault, with the right severity and value:**
  - DB down → `APIErrorRateHigh` (critical);
  - table lock → `APILatencyHigh` for p99, p95 and p90;
  - sustained load → `APIRequestRateHigh`.
- **The fault test found a rule bug, which is now fixed:**
  - Series with no `url_rule` label diluted the error ratio, so a 93% error rate read as 0.36%.
  - Fixed in this branch, with a promtool regression test that fails on the old filter.
- **What doesn't break:** no API pod restarted during any of the three faults, and the lock fault caused no 5xx.

Captured 2026-12-21/22 (UTC) by Claude (run on Akhil's machine at Akhil's request), on branch `feat/ex11-dashboards-alerts`, image `sha-56b3fb2` (the same tag as release PR #25).

## Setup
- **Traffic:** an in-cluster pod on the `dependent_services` node runs a small Python client (`GET /api/v1/students`) and prints, every 30 s, the requests per second, status codes, p50 and p99.
  - Baseline: 1 thread, 0.5 s pause, about 2 req/s.
  - Load: 8 threads, no pause, aimed at the Service IP. The first load run resolved the Service name on every request and CoreDNS used about 0.37 CPU.
- **Alert times** are from Prometheus `/api/v1/alerts` (`activeAt` is when the alert went pending) and Alertmanager `/api/v2/alerts` (`startsAt` is when it fired).
- **Slack:** the webhook is still the placeholder, so every notification fails at Slack (`notify retry canceled due to unrecoverable error`). That failure shows Alertmanager routed and tried to send each alert. Real delivery is evidence 07.

## Before / after #22
```text
$ promql: resets(flask_http_request_duration_seconds_count{job="student-api"}[10m])
old pods (student-api-976b8db69-*, label path=...)    5, 3   <- each scrape hits a different worker
new pods (student-api-86b5f4687b-*, label url_rule=...) 0, 0
```

## Fault 1: DB down → APIErrorRateHigh (critical)
```text
inject : 2026-12-21T21:26:50Z  kubectl -n student-api annotate cluster postgres-cluster cnpg.io/hibernation=on
restore: 2026-12-21T21:35:14Z  kubectl -n student-api annotate cluster postgres-cluster cnpg.io/hibernation=off

traffic (every 30 s)
21:26:42 rps=1.9 {200: 58}
21:27:12 rps=0.6 {200: 16, 500: 1}
21:27:42 rps=1.3 {TimeoutError: 1, 500: 39}
21:28:42 rps=1.8 {500: 55}
...
21:35:11 rps=1.8 {500: 54}
21:35:41 rps=1.5 {500: 24, 200: 22}   <- back ~30 s after restore, no stale-connection errors (pool_pre_ping)

API log: psycopg.OperationalError: connection to server at "10.101.167.182", port 5432 failed: Connection refused

APIErrorRateHigh   pending 21:33:18Z  firing 21:34:18Z  value 9.30e-01 (93% 5xx)  severity=critical
APILatencyHigh p99 pending 21:28:18Z  (connect retries push p99 to ~2 s; resolved after restore)
```

**Why it took 7 minutes to fire (bug found):**
- The old pods' series ended at about 21:24 but stayed in the 10-minute window.
- They carry `path`, not `url_rule`, so `url_rule!~"/metrics|/healthcheck"` matched them.
- Their reset-every-scrape counters read as about 69k requests.

```text
$ promql: sum by (url_rule,status)(increase(flask_http_request_duration_seconds_count{job="student-api"}[10m]))   @ ~21:30
{status="200"}                               69047.75   <- old pods, no url_rule, bogus resets
{status="200",url_rule="/healthcheck"}         233.50
{status="200",url_rule="/api/v1/students"}      58.23
{status="500",url_rule="/api/v1/students"}     248.28
=> ratio 248 / 69,354 = 0.36%  (threshold 5%)
```

As soon as those series left the window, the alert fired.

**Fix:**
- `excludeRoutes: "|/metrics|/healthcheck"`. The empty first alternative also excludes series with no `url_rule`.
- The same filter in `scripts/dashboards.py`.
- New promtool case "APIErrorRateHigh with stale unlabelled series". `make rules-check` passes with the fix (8 rules, all tests SUCCESS) and fails on the old filter.

## Fault 2: table lock → APILatencyHigh p99, p95, p90 (warning)
```text
lock: 21:43:11Z → 21:52:31Z, 270 × in postgres-cluster-1:
      BEGIN; LOCK TABLE students IN ACCESS EXCLUSIVE MODE; SELECT pg_sleep(1.5); COMMIT;  then sleep 0.5

traffic (every 30 s): every request 200, p50 ~1 s
21:48:10 rps=0.9 {200: 27} p50 1008ms p99 1842ms
21:49:10 rps=0.8 {200: 25} p50 1025ms p99 1578ms
21:49:40 rps=0.9 {200: 27} p50 1017ms p99 1694ms

               pending (Prometheus)   firing (Alertmanager)   value
p99 (> 0.5s)   21:43:48Z              21:48:48Z               2.47 s
p95 (> 0.25s)  21:44:18Z              21:49:18Z               2.35 s
p90 (> 0.1s)   21:44:48Z              21:49:48Z               2.19 s

API pods: 0 restarts.
```

The quantiles fire in order of their thresholds: p99 has the highest threshold yet crosses it first, because it reacts to the slowest requests. `APIErrorRateHigh` resolved during this fault, once the fault 1 errors left its window.

## Fault 3: load → APIRequestRateHigh (warning)
The first two runs, at 21:52 and 22:03, did not hold 300 req/s for the full 5 minutes:
- **Run 1:** the Mac host was overloaded (load average about 9). All three nodes sat at about 80% CPU while the API pods used less, and throughput fell from about 420 to about 110–190 req/s at 21:59.
- **Run 2:** the Mac went to sleep at about 22:05.

These were host limits, not API limits. Run 3, with `caffeinate`:
```text
load: 2026-12-22T08:12:15Z, 8 threads, 840 s (first 2 minutes slowed while Argo CD recovered from the sleep)
08:14:55 rps=499.9   08:15:25 rps=617.1   08:16:25 rps=673.1   08:17:55 rps=673.9
08:19:25 rps=339.9   08:20:55 rps=732.8   08:21:55 rps=553.6   08:22:25 rps=645.0
every request 200; p99 73–116 ms once warm

APIRequestRateHigh  pending 08:17:18Z  firing 08:22:18Z  value 580 req/s  "API is serving 580 requests/s"
```

These numbers are higher than the capacity run in evidence 02 (574 req/s at concurrency 8). That run went through the Service name, and #22's image now sums the workers correctly. Treat 02 as a lower bound.

## Side detection: PodRestarted (argocd)
After the laptop woke at about 08:05, Argo CD's repo server and API server failed their liveness probes and were restarted:
- the kubelet reported `failed to sync configmap cache: timed out`;
- the probes reported `context deadline exceeded`.

`PodRestarted{component="argocd"}` fired for both, at 08:07:34Z and 08:14:04Z. During that window the Argo CD apps showed sync status `Unknown`, because the repo server was refusing connections. They recovered once the repo server came back. The `kubelet uptime` guard did not hide these restarts: the kubelets didn't restart, the VM only paused.

## Not covered here
- Slack delivery (evidence 07): needs `make slack-webhook`.
- `NodeDiskUsageHigh`: unit-tested only (evidence 01).
