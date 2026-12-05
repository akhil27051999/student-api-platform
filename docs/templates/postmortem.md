# Postmortem: <short title>

<!--
Copy to docs/postmortems/YYYY-MM-DD-short-slug.md.
Blameless: describe what the system and process allowed, not who got it wrong.
Every claim needs evidence: a timestamp, a graph, a log line or command output.
Use real times in UTC from Prometheus, Loki, kubectl events or Slack.
-->

| Field | Value |
|---|---|
| Date | YYYY-MM-DD |
| Author | |
| Status | Draft / Final |
| Severity | SEV1 / SEV2 / SEV3 |
| Duration | <detect → resolve, minutes> |
| Trigger | Real incident / Chaos experiment ([link](../experiments/...)) |

## Summary
<!-- 3–4 sentences: what broke, who was affected, how long, how it was fixed. -->

## Impact
<!-- Measured: failed requests, error rate, latency, error budget consumed (% of the 30-day budget). -->

## Detection
<!-- How did we find out: alert, dashboard, user? How long from start to detection?
If an alert should have fired and didn't, that's an action item. -->

## Timeline (UTC)
| Time | Event | Evidence |
|---|---|---|
| HH:MM | Fault begins | |
| HH:MM | First alert fires | |
| HH:MM | Mitigation applied | |
| HH:MM | Recovery verified | |

## Root cause
<!-- Use "5 whys" or a contributing-factors list. Stop at something you can change.
"Human error" is never a root cause; ask why the system allowed it. -->

## Mitigation and resolution
<!-- What stopped the impact, and what fixed the cause (these are often different). -->

## What went well
- 

## What went wrong
- 

## Where we got lucky
- 

## Action items
| # | Action | Type (prevent / detect / mitigate) | Owner | Status / link |
|---|---|---|---|---|
| 1 | | | | |

## Lessons learned
<!-- What you know now that you didn't before. In your own words. -->
