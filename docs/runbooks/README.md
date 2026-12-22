# Runbooks

One file per alert, named exactly after the alert: `<AlertName>.md`, created from [../templates/runbook.md](../templates/runbook.md).
Every alert rule must set `annotations.runbook_url` to its file. An alert without a runbook doesn't get merged.

Rules: [helm/observability-config/templates/rules.yaml](../../helm/observability-config/templates/rules.yaml). Thresholds and their reasons: [values.yaml](../../helm/observability-config/values.yaml). Routing to Slack and the decisions: [ADR-0009](../adr/0009-alerting-rules-dashboards-slack.md). Each rule has a promtool unit test that fires on a fault and stays quiet without one (`make rules-check`).

| Alert | Severity | Threshold | Why this number | Runbook | `runbook_url` set? |
|---|---|---|---|---|---|
| NodeCPUHigh | warning | VM CPU > 80% for 10m | Idle is ~20%. Cluster boot peaked at 78% for under 3 min. | [NodeCPUHigh](NodeCPUHigh.md) | ✅ |
| NodeDiskUsageHigh | warning | `/var` > 80% for 5m | Kubelet image GC starts at 85% and eviction at 90%. Currently 29%. | [NodeDiskUsageHigh](NodeDiskUsageHigh.md) | ✅ |
| APIErrorRateHigh | critical | 5xx > 5% over 10m, with at least 20 requests | No 5xx in any Ex 1–10 run. 1 in 20 failing is an outage, a single request isn't. | [APIErrorRateHigh](APIErrorRateHigh.md) | ✅ |
| APILatencyHigh | warning | p90 > 0.1 s, p95 > 0.25 s, p99 > 0.5 s, for 5m | p99 is 11 ms unloaded and 111 ms at saturation. Thresholds sit above anything load caused, on histogram bucket bounds. | [APILatencyHigh](APILatencyHigh.md) | ✅ |
| APIRequestRateHigh | warning | > 300 req/s for 5m | Measured saturation is ~570 req/s and baseline is ~0. Past half of capacity. | [APIRequestRateHigh](APIRequestRateHigh.md) | ✅ |
| PodRestarted | critical (Postgres, Vault), warning (Argo CD) | Container started < 10 min ago, not in the first 15 min after a kubelet start | A restart of any of the three is user-visible (DB errors, sealed Vault, paused deploys). Cluster starts would otherwise page every time. | [PodRestarted](PodRestarted.md) | ✅ |

Before writing a runbook, name the user impact. If there is none, the alert should probably be a ticket, not a page.
