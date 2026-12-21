# Ex 11 / 02: API capacity and latency, measured (the basis for the thresholds)

**Proves:** the thresholds for `APILatencyHigh` and `APIRequestRateHigh` come from a measurement on this cluster, not from guesses. The numbers are recorded in [ADR-0009](../../adr/0009-alerting-rules-dashboards-slack.md) and [values.yaml](../../../helm/observability-config/values.yaml).

Captured 2026-12-21 (UTC) by Claude (run on Akhil's machine at Akhil's request).
- **Load generator:** a pod on the `database` node, so it doesn't compete with the API on the `application` node. It runs the API image's own Python (threads + `urllib`) against `http://student-api.student-api.svc/api/v1/students`, 30 s per concurrency step.
- **Target:** 2 API pods × 2 gunicorn workers, image `sha-633722d`, with a near-empty `students` table.

```text
$ kubectl -n student-api run loadtest --image=ghcr.io/akhil27051999/student-api:sha-633722d ... python /load/load.py
{"concurrency": 1, "seconds": 30, "requests": 8743, "rps": 291.4, "p50_ms": 2.8, "p90_ms": 5.0, "p95_ms": 6.4, "p99_ms": 11.1, "max_ms": 136.7, "codes": {"200": 8743}}
{"concurrency": 4, "seconds": 30, "requests": 14824, "rps": 494.1, "p50_ms": 5.4, "p90_ms": 14.8, "p95_ms": 27.1, "p99_ms": 40.0, "max_ms": 172.9, "codes": {"200": 14824}}
{"concurrency": 8, "seconds": 30, "requests": 17206, "rps": 573.5, "p50_ms": 8.7, "p90_ms": 38.4, "p95_ms": 44.9, "p99_ms": 58.9, "max_ms": 115.2, "codes": {"200": 17206}}
{"concurrency": 16, "seconds": 30, "requests": 15722, "rps": 524.1, "p50_ms": 19.6, "p90_ms": 63.6, "p95_ms": 76.3, "p99_ms": 110.9, "max_ms": 405.5, "codes": {"200": 15722}}
```

| Concurrency | req/s | p50 | p90 | p95 | p99 | Errors |
|---|---|---|---|---|---|---|
| 1 | 291 | 2.8 ms | 5.0 ms | 6.4 ms | 11.1 ms | 0 |
| 4 | 494 | 5.4 ms | 14.8 ms | 27.1 ms | 40.0 ms | 0 |
| 8 | **574** | 8.7 ms | 38.4 ms | 44.9 ms | 58.9 ms | 0 |
| 16 | 524 | 19.6 ms | 63.6 ms | 76.3 ms | **110.9 ms** | 0 |

How the thresholds follow from this:
- **Saturation:** about 570 req/s. Above 8 concurrent, throughput drops and latency climbs. `APIRequestRateHigh` fires at **300 req/s**, past half of capacity.
- **Latency:** even saturated, p99 stayed at 111 ms. The latency alerts sit above anything load alone produced: **p90 0.1 s, p95 0.25 s, p99 0.5 s**. Firing therefore means a fault (lock, CPU starvation), not traffic. Each value is a histogram bucket bound of `prometheus_flask_exporter`.
- **Limits:** this is one run on an almost empty table, and `GET /api/v1/students` returns every row. Re-measure when the data or replica count changes (ADR-0009 follow-ups).
