# Runbook: APIErrorRateHigh

| Field | Value |
|---|---|
| Severity | critical |
| Fires when | More than 5% of API requests returned 5xx over the last 10 minutes, with at least 20 requests in that window, for 1m. `/metrics` and `/healthcheck` don't count. |
| Source | `helm/observability-config/templates/rules.yaml` (group `student-api`), thresholds in `helm/observability-config/values.yaml` |
| Owner | Akhil |
| Related SLO | availability (B4) |

## What it means
Users are getting server errors. The API answered, but failed.

## User impact
At least 1 request in 20 fails. Create, read, update or delete calls return 500.

## Diagnosis
1. What's the exception? Go to Grafana > Student API Platform > **API error logs** > "Errors: ERROR, tracebacks, 5xx", or in Explore:
   `{app="student-api"} |~ "ERROR|Traceback"`
2. Which routes? Grafana > Student API > "Requests/s by route and status".
3. Is the DB up? Check Grafana > Postgres > "Exporter up" and "Connections", then run `make kubectl ARGS="-n student-api get cluster postgres-cluster"`. A `psycopg.OperationalError` in the logs means the DB is down or restarting; see [PodRestarted](PodRestarted.md).
4. Did a release just happen? `make argocd-status`: is the `student-api` revision new? Compare `image.tag` in `helm/student-api/values.yaml` with the last good one.

## Mitigation
- **Bad release:** revert the image-tag bump commit on `main`. Argo CD rolls back within about 3 minutes. Don't `kubectl set image`, because Argo CD reverts it.
- **DB down:** restore the DB first. The API recovers on its own (`pool_pre_ping`, Ex 7).
- **Secret missing or out of date:** `make kubectl ARGS="-n student-api get externalsecret"` should show `SecretSynced`. If it doesn't, Vault may be sealed (`make vault-unseal`).

## Verify recovery
"5xx, last 10 min" falls below 5% and the alert resolves. It can take up to 10 minutes, because the window has to roll past the errors. `make postman-k8s` passes.

## Escalation
5xx with an empty error log means the request failed before Flask (gunicorn worker timeout or kill). Check `make kubectl ARGS="-n student-api logs deploy/student-api"` for `WORKER TIMEOUT`.

## History
- 2026-12-21: DB hibernated 21:26:50 → fired 21:34:18 at 93% 5xx. Delayed 7 min by old-image series without `url_rule` diluting the ratio; filter fixed ([evidence 06](../evidence/ex11/06-fault-api.md)).
- See [evidence/ex11](../evidence/ex11/).
