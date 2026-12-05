# Runbook: <AlertName>

<!--
Copy to docs/runbooks/<AlertName>.md. The file name must match the alert name exactly.
Link it from the alert rule:  annotations.runbook_url: <repo URL>/docs/runbooks/<AlertName>.md
Write it for someone woken at 3 a.m. who has never seen this system:
use copy-pasteable commands and no theory.
If you can't write the Mitigation section, ask whether this alert should page anyone at all.
-->

| Field | Value |
|---|---|
| Severity | critical / warning |
| Fires when | `<PromQL expression>` for `<duration>` |
| Source | `helm/prometheus/values.yaml` (rule group: <name>) |
| Owner | <who> |
| Related SLO | <link to docs/slo.md section, or "none"> |

## What it means
<!-- One or two sentences in plain language. -->

## User impact
<!-- What users actually experience, if anything. If there's no impact, should this be a ticket instead of a page? -->

## Diagnosis
<!-- Ordered steps. Each step: command → what good output looks like → what bad output means. -->
1. Check: `kubectl ...`
   - Expected:
   - If not:
2. Dashboard: <Grafana dashboard + panel>
3. Logs: `{namespace="...", app="..."} | json | ...`

## Mitigation
<!-- The fastest way to stop the impact, even if it doesn't fix the cause (roll back, scale, fail over). -->
1.

## Verify recovery
<!-- How you know it's over: the metric/query and the value it should return. -->

## Escalation
<!-- When to stop and escalate, and to whom/what. -->

## History
<!-- Links to postmortems where this alert fired. -->
- 
