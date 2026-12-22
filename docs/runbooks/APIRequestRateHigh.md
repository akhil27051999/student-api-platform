# Runbook: APIRequestRateHigh

| Field | Value |
|---|---|
| Severity | warning |
| Fires when | `sum(rate(flask_http_request_duration_seconds_count{job="student-api",url_rule!~"/metrics|/healthcheck"}[5m])) > 300` for 5m |
| Source | `helm/observability-config/templates/rules.yaml` (group `student-api`), threshold in `helm/observability-config/values.yaml` |
| Owner | Akhil |
| Related SLO | none yet (B4) |

## What it means
The API has served more than 300 requests/s for 5 minutes. The measured saturation of 2 pods × 2 gunicorn workers is about 570 req/s, and baseline user traffic is close to 0. This is past half of capacity.

## User impact
None yet. Latency rises as traffic nears ~570 req/s, and past that, requests queue.

## Diagnosis
1. Which routes and status codes? Check Grafana > Student API > "Requests/s by route and status". Mostly 4xx means bad clients, not real load.
2. Who is calling? Look at client IPs and user agents in the access log:
   `{app="student-api"} != "kube-probe" != "Blackbox-Exporter" != "Prometheus/"`
3. Is a load test running? Check for `loadtest` pods with `make kubectl ARGS="get pods -A | grep -i load"`.

## Mitigation
- **Expected load:** raise `replicaCount` in `helm/student-api/values.yaml` (PR → Argo CD). Check that the `application` node has CPU and memory headroom first (Grafana > Kubernetes > "Memory requests vs allocatable").
- **Unwanted load:** stop the source.

## Verify recovery
"Requests/s (user traffic)" drops below 300 and the alert resolves.

## Escalation
Regular load above 300 req/s means the capacity numbers in `helm/observability-config/values.yaml` need re-measuring at the new size. HPA arrives in B2.

## History
- 2026-12-22: 8 clients, ~500–730 req/s → fired 08:22:18 at 580 req/s, all 200s. Two earlier runs failed to sustain 300 req/s because the Mac host was CPU-starved / slept ([evidence 06](../evidence/ex11/06-fault-api.md)).
- See [evidence/ex11](../evidence/ex11/).
