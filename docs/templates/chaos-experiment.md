# Experiment: <fault being injected>

<!--
Copy to docs/experiments/YYYY-MM-DD-short-slug.md. Fill in everything above "Results"
BEFORE you inject anything. Writing the hypothesis afterwards defeats the purpose.
Each experiment that shows a weakness gets a postmortem.
-->

| Field | Value |
|---|---|
| Date | YYYY-MM-DD |
| Roadmap phase | 7 |
| Target | <workload / node / dependency> |
| Blast radius | <what can be affected; what is explicitly out of scope> |
| Abort condition | <the signal that makes you stop and roll back immediately> |

## Steady state
<!-- Measurable "normal" with the query and its current value.
e.g. availability SLI query = 99.9x%, p99 latency = N ms, replicas = 3/3 -->

## Hypothesis
<!-- "When <fault>, <steady-state metric> will stay within <bound>, and <alert> will fire within <N> min." -->

## Method
<!-- Exact commands to inject the fault, plus how load is generated during the test (k6/locust). -->
1.

## Rollback
<!-- Exact commands to undo the fault if the abort condition is hit. -->

---

## Results
<!-- Fill in after running. Times in UTC, with graphs/screenshots. -->
- Hypothesis held? Yes / No
- Observed:
- Alerts fired (name, time):
- Recovery time:

## Follow-up
- Postmortem: [link](../postmortems/...) / not needed because ...
- Fixes:
