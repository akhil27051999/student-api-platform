# Runbook: NodeCPUHigh

| Field | Value |
|---|---|
| Severity | warning |
| Fires when | `(1 - avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m]))) * 100 > 80` for 10m |
| Source | `helm/observability-config/templates/rules.yaml` (group `node`), threshold in `helm/observability-config/values.yaml` |
| Owner | Akhil |
| Related SLO | none yet (B4) |

## What it means
The CPU node-exporter sees has been more than 80% busy for 10 minutes. All three Minikube nodes are containers on one 6-vCPU Colima VM, so node-exporter reports the **VM's** CPU and all three instances fire together.

## User impact
Everything slows at once. API latency rises (`APILatencyHigh` may follow), probes time out, and slow-to-answer pods can be restarted by their liveness probes.

## Diagnosis
1. Which pods are using the CPU?
   ```bash
   make kubectl ARGS="top pods -A --sort-by=cpu"     # needs metrics-server; otherwise use the dashboard below
   ```
   Grafana > Student API Platform > Nodes > "CPU used by pods, per node". The node with the tallest line has the culprit.
2. Is it this cluster or something else on the Mac? Inside the VM, run `colima ssh -- top -b -n1 | head -20`. High CPU from a process that isn't a pod (for example a Docker build) is outside the cluster.
3. Did a deploy just happen? Run `make argocd-status`. Image pulls and pod starts cause short spikes, but those don't last 10 minutes.

## Mitigation
1. A runaway pod: delete it if a controller will recreate it, or scale its Deployment down in Git.
2. Load on the API: see [APIRequestRateHigh](APIRequestRateHigh.md).
3. Not the cluster: stop the other work on the Mac, or give Colima more CPUs (`colima stop && colima start --cpu 8`, ADR-0004).

## Verify recovery
In Grafana > Nodes, the "CPU busy %" line drops below 80%, and the alert resolves on the next evaluation.

## Escalation
If 80% is the normal state with nothing abnormal running, the VM is undersized for the stack. Record it in ADR-0008's capacity follow-ups.

## History
- 2026-12-21: injected fault, two pods with `nice 19` busy loops on the application and database nodes. See [evidence/ex11](../evidence/ex11/).
