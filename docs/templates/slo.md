# Service Level Objectives: <service>

<!--
Copy to docs/slo.md. One section per SLO. Start with ONE availability SLO and ONE latency SLO.
Each SLI must be a query you can run today, not an aspiration.
-->

## Service
<!-- What the service does, who its users are, and which user journeys matter. -->

## SLO 1: Availability
| Field | Value |
|---|---|
| SLI (good / valid) | <definition in words: which requests count as good and as valid, and which are excluded> |
| Query | `<PromQL ratio>` |
| Measured at | <where: ingress / app / blackbox probe, and why there> |
| Target | <e.g. 99.x %> |
| Window | 30 days rolling |
| Error budget | <(1 − target) × requests or minutes in the window, as a number> |

## SLO 2: Latency
| Field | Value |
|---|---|
| SLI | <proportion of valid requests faster than N ms> |
| Query | `<PromQL>` |
| Target | |
| Window | 30 days rolling |

## Why these targets
<!-- Justify the number from the measured baseline. Don't choose it because it sounds good. -->

## Alerting
| Alert | Burn rate | Long window | Short window | Severity | Runbook |
|---|---|---|---|---|---|
| | | | | page | [link](runbooks/...) |
| | | | | ticket | [link](runbooks/...) |

## Error budget policy
<!-- What happens when the budget runs out (freeze releases? reliability work only?) and who decides. -->

## Review
<!-- When and how the SLOs get reviewed. Note changes with dates. -->
