# Ex 11 / 01: Every alert rule fires on its fault and stays quiet without it (promtool)

**Proves:** the 8 rules in `helm/observability-config` are valid PromQL. Each alert has a promtool unit test with at least one case that must fire and one that must stay quiet. The tests also pin the exact labels and annotations, so the Slack text and the `runbook_url` are checked too.

Captured 2026-12-21 (UTC) by Claude (run on Akhil's machine at Akhil's request) on branch `feat/ex11-dashboards-alerts`. promtool runs in `quay.io/prometheus/prometheus:v3.17.0`, the cluster's Prometheus version.

```text
$ make rules-check
scripts/check-rules.sh
Checking rules.yaml
  SUCCESS: 8 rules found
Processing test file: rules_test.yaml
  SUCCESS
```

What the 14 evaluations in [`tests/rules_test.yaml`](../../../helm/observability-config/tests/rules_test.yaml) check:

| Alert | Fires on | Stays quiet on |
|---|---|---|
| NodeCPUHigh | 90% busy for 20 min (summary `CPU on n1 is 90%`) | the same at 10 min (still inside `for: 10m`); a 10%-busy node |
| NodeDiskUsageHigh | `/var` 85% full for 10 min | the same at 3 min; a node at 50% |
| APIErrorRateHigh | 2 of 12 req/min are 5xx: `16.7% of API requests failed`. 1000 `/metrics` scrapes/min are excluded, so they don't dilute the ratio. | 33% 5xx, but only 15 requests in 10 min (below the 20-request minimum) |
| APILatencyHigh | buckets giving p90 = 250 ms, p95 = 500 ms, p99 = 900 ms: all three quantiles fire | at 4 min (inside `for: 5m`); every request ≤ 0.1 s, even with slow `/metrics` series present |
| APIRequestRateHigh | 333 req/s for 12 min. 1500 req/s of `/healthcheck` is excluded. | at 3 min |
| PodRestarted | `vault-0` started 5 min ago, kubelet up 25 min: critical, `component=vault` | 15 min after the restart; a Postgres container started long ago; an API container (out of scope); a restart 400 s after a kubelet start (suppressed for the first 900 s) |
