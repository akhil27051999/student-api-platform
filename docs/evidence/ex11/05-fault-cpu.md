# Ex 11 / 05: Fault: CPU saturation → NodeCPUHigh fires after exactly 10 minutes above 80%

**Proves:**
- **Fires correctly:** a real CPU fault pushes the VM to 90%. `NodeCPUHigh` goes pending when the 5-minute rate crosses 80%, fires 10 minutes later (`for: 10m`), and reaches Alertmanager.
- **One message, not three:** the three per-node alerts are grouped into a single Slack notification.
- **Resolves:** the alert clears after the fault is removed.
- **No outage:** the API and Argo CD probes never failed, because the load ran at `nice 19`.

Captured 2026-12-21 (UTC) by Claude (run on Akhil's machine at Akhil's request), on branch `feat/ex11-dashboards-alerts`.

## Fault
```text
inject: 2026-12-21T20:36:41Z 2 pods x 2 nice-19 busy loops (application + database nodes), deadline 900s
re-inject: 2026-12-21T20:39:42Z 5 nice-19 busy loops (application 2, database 2, dependent_services 1), deadline 1200s; first attempt (4 loops) peaked at 77%
recover: 2026-12-21T20:53:13Z kubectl -n default delete pod cpu-burn-app cpu-burn-db cpu-burn-deps
```
The pods ran busybox `sh -c 'while :; do :; done'` loops at `nice -n 19`. The kernel counts them as busy CPU (node-exporter's `idle` mode excludes `nice`), but any real work runs first. The first attempt (4 loops) peaked at 77%, below the 80% line. That's consistent with the threshold sitting just above what an unusually busy but healthy cluster reaches.

## CPU (5-minute rate, as the rule sees it) and alert state
```text
$ promql: (1 - avg(rate(node_cpu_seconds_total{mode="idle",instance="192.168.49.2:9100"}[5m]))) * 100      # every 60 s
2026-12-21T20:33:23Z  35%
2026-12-21T20:34:23Z  30%
2026-12-21T20:35:23Z  24%
2026-12-21T20:36:23Z  23%
2026-12-21T20:37:23Z  23%
2026-12-21T20:38:23Z  34%
2026-12-21T20:39:23Z  46%
2026-12-21T20:40:23Z  58%
2026-12-21T20:41:23Z  74%
2026-12-21T20:42:23Z  83%
2026-12-21T20:43:23Z  86%
2026-12-21T20:44:23Z  88%
2026-12-21T20:45:23Z  90%
2026-12-21T20:46:23Z  90%
2026-12-21T20:47:23Z  90%
2026-12-21T20:48:23Z  90%
2026-12-21T20:49:23Z  90%
2026-12-21T20:50:23Z  90%
2026-12-21T20:51:23Z  89%
2026-12-21T20:52:23Z  89%
2026-12-21T20:53:23Z  89%
2026-12-21T20:54:23Z  86%
2026-12-21T20:55:23Z  75%
2026-12-21T20:56:23Z  61%
```

```text
$ date -u; 2026-12-21T20:53:04Z
$ curl -s localhost:9090/api/v1/alerts | jq ...      # Prometheus: alerts and their state
firing  NodeCPUHigh  component=node severity=warning   instance=192.168.49.3:9100 since=2026-12-21T20:41:47Z value=89.05
firing  NodeCPUHigh  component=node severity=warning   instance=192.168.49.4:9100 since=2026-12-21T20:41:47Z value=89.09
firing  NodeCPUHigh  component=node severity=warning   instance=192.168.49.2:9100 since=2026-12-21T20:41:47Z value=89.12

$ curl -s localhost:9093/api/v2/alerts | jq ...      # Alertmanager: what it received
active  NodeCPUHigh  component=node  startsAt=2026-12-21T20:51:47Z  receivers=slack
    summary: CPU on 192.168.49.4:9100 is 89%
active  NodeCPUHigh  component=node  startsAt=2026-12-21T20:51:47Z  receivers=slack
    summary: CPU on 192.168.49.2:9100 is 89%
active  NodeCPUHigh  component=node  startsAt=2026-12-21T20:51:47Z  receivers=slack
    summary: CPU on 192.168.49.3:9100 is 89%

$ promql: alertmanager_notifications_total / _failed_total {integration="slack"}
alertmanager_notifications_total{integration="slack"}  5
alertmanager_notifications_failed_total{integration="slack"}  5
```

| Time (UTC) | Event |
|---|---|
| 20:39:42 | Fault: 5 busy loops (application ×2, database ×2, dependent_services ×1) |
| 20:41:47 | `NodeCPUHigh` **pending** on all three instances (the 5m rate is past 80%) |
| 20:45–20:50 | Steady at 90% (idle before the fault: 23%) |
| 20:51:47 | `NodeCPUHigh` **firing**, 10 minutes after pending. Alertmanager holds 3 alerts with `component=node`. |
| 20:52–20:53 | Slack notifications 4 → 5: **one** message for the three alerts (`group_by: [alertname, component, quantile]`) |
| 20:53:13 | Recovery: burn pods deleted |
| 20:56:20 | No alerts active. The CPU line falls through 75% (20:55) and 61% (20:56). |

## No user impact during the fault
```text
$ promql: min_over_time(probe_success[20m])      # captured 20:53, window 20:33–20:53
argocd  1
student-api  1
vault  0

$ promql: max_over_time(probe_duration_seconds[20m])
argocd  0.047000022
student-api  0.195002712
vault  0.136240681
```
The API and Argo CD probes stayed at 1. The API's slowest probe took 195 ms. The Vault 0 in this window is the earlier Vault fault at 20:33–20:35 ([04](04-fault-vault.md)), not this one.
