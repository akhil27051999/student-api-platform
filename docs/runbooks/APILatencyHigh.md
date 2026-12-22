# Runbook: APILatencyHigh

| Field | Value |
|---|---|
| Severity | warning |
| Fires when | One rule per quantile, all over 5 minutes of user traffic (not `/metrics` or `/healthcheck`), each for 5m, and only while there is at least 0.05 req/s: **p90 > 0.1 s**, **p95 > 0.25 s**, **p99 > 0.5 s**. The `quantile` label says which. |
| Source | `helm/observability-config/templates/rules.yaml` (group `student-api`), thresholds in `helm/observability-config/values.yaml` |
| Owner | Akhil |
| Related SLO | latency (B4) |

## What it means
The API is slower than load alone has ever made it. Measured in-cluster, p99 was 11 ms unloaded and 111 ms at saturation (16 concurrent, ~520 req/s). Crossing these lines means something is blocking requests, not just traffic.

## User impact
Requests take a noticeable time: a quarter to half a second, or more for the slowest 1%.

## Diagnosis
1. Are all routes slow, or one? Check Grafana > Student API > "p95 latency by route".
2. **DB lock or long transaction?** Check Grafana > Postgres > "Longest open transaction / waiting backends". Waiting backends above 0 together with a long transaction means a lock. To find the blocker:
   ```bash
   make kubectl ARGS="-n student-api exec -it postgres-cluster-1 -- psql -U postgres -d student_postgres_db -c \"select pid, state, now()-xact_start as age, wait_event_type, left(query,60) from pg_stat_activity where datname='student_postgres_db' order by age desc nulls last;\""
   ```
3. **CPU starvation?** Check whether [NodeCPUHigh](NodeCPUHigh.md) is firing, and look at Grafana > Student API > "CPU per pod".
4. **Too much traffic?** Check whether [APIRequestRateHigh](APIRequestRateHigh.md) is firing.

## Mitigation
- **Lock:** end the blocking session: `select pg_terminate_backend(<pid>);` with the pid from step 2.
- **CPU:** see NodeCPUHigh.
- **Load:** see APIRequestRateHigh. The quick fix is to raise `replicaCount` in `helm/student-api/values.yaml`.

## Verify recovery
In Grafana > Student API > "Latency percentiles", all lines are back under the alert lines. The alerts resolve once the 5-minute rate window has passed.

## Escalation
Slow with no lock, no CPU pressure and normal traffic: profile the slow route and open a postmortem.

## History
- 2026-12-21: repeated 1.5 s `ACCESS EXCLUSIVE` locks on `students` → p99/p95/p90 fired 21:48:48 / 21:49:18 / 21:49:48, ~2.2–2.5 s, no 5xx ([evidence 06](../evidence/ex11/06-fault-api.md)).
- See [evidence/ex11](../evidence/ex11/).
