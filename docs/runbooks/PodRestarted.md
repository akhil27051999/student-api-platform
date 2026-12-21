# Runbook: PodRestarted

| Field | Value |
|---|---|
| Severity | critical (`component=postgres`, `component=vault`), warning (`component=argocd`) |
| Fires when | A Postgres, Vault or Argo CD container started less than 10 minutes ago: `time() - kube_pod_container_state_started < 600`. That covers both an in-place restart and a recreated pod. No `for`. Suppressed for the first 15 minutes after any kubelet starts (`make cluster-up` restarts everything). |
| Source | `helm/observability-config/templates/rules.yaml` (group `platform-restarts`), thresholds in `helm/observability-config/values.yaml` |
| Owner | Akhil |
| Related SLO | none yet (B4) |

## What it means
One of the three stateful platform components restarted. The `component` label says which one, and `pod`/`container` say exactly what.

## User impact
- **postgres:** API requests that touch the DB fail (500) until Postgres accepts connections again. Usually under a minute.
- **vault:** Vault comes back **sealed**. Running pods keep their Secrets, but ESO can't refresh them, and a new API or Postgres pod that needs a fresh Secret won't start until you unseal.
- **argocd:** deploys and self-heal pause. Nothing that's already running is affected.

## Diagnosis
1. Which container, and why did it stop?
   ```bash
   make kubectl ARGS="-n <namespace> describe pod <pod>"     # Last State: Terminated, Reason, Exit Code
   ```
   - `OOMKilled` → it hit its memory limit. Compare with Grafana > Kubernetes > "Memory requests vs allocatable" and the limits in `helm/values/<component>.yaml`.
   - `Error` with exit code 255 on every pod at the same time → the node or VM restarted. Check node age with `make cluster-status`.
   - No previous state, and a new pod name or age → the pod was deleted or rescheduled (`make kubectl ARGS="get events -n <namespace> --sort-by=.lastTimestamp"`).
2. Logs of the previous run: `make kubectl ARGS="-n <namespace> logs <pod> -c <container> --previous"`.
3. Dashboard: Grafana > Student API Platform > Kubernetes > "Time since container start".

## Mitigation
- **vault:** `make vault-unseal`, then `make kubectl ARGS="-n vault exec vault-0 -- vault status"` should show `Sealed false`.
- **postgres:** CloudNativePG restarts it on its own. Watch `make kubectl ARGS="-n student-api get cluster postgres-cluster"` until it reports `Cluster in healthy state`. Then run `make postman-k8s`.
- **argocd:** nothing to do if the pod is Running. `make argocd-status` should show every app Synced and Healthy.
- **Crash loop** (it keeps firing, with the restart count rising): fix the cause from step 1. For an OOM, raise the limit in Git. Never `kubectl edit`, because Argo CD reverts it.

## Verify recovery
- **Alert:** resolves on its own 10 minutes after the last start.
- **Vault:** `probe_success{target="vault"}` is `1` again (Grafana > Endpoints).
- **Postgres:** `cnpg_collector_up` is `1`.

## Escalation
Restarts on all three at the same moment mean the VM restarted. Check `colima status` and the Mac's memory pressure. Repeated OOM kills: record them in `docs/postmortems/` and revisit the sizing in ADR-0008.

## History
- 2026-12-21: fired for `argocd` when `make argocd-bootstrap` recreated the application controller, and for `vault` on an injected fault (`kubectl delete pod vault-0`). See [evidence/ex11](../evidence/ex11/).
