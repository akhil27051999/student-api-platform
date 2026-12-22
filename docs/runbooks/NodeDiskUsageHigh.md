# Runbook: NodeDiskUsageHigh

| Field | Value |
|---|---|
| Severity | warning |
| Fires when | `(1 - node_filesystem_avail_bytes{mountpoint="/var",fstype="ext4"} / node_filesystem_size_bytes{...}) * 100 > 80` for 5m |
| Source | `helm/observability-config/templates/rules.yaml` (group `node`), threshold in `helm/observability-config/values.yaml` |
| Owner | Akhil |
| Related SLO | none yet (B4) |

## What it means
`/var` on the nodes is more than 80% full. Inside each Minikube node, `/var` is the Colima VM's disk, which holds container images, every PersistentVolume (local-path: Postgres, Prometheus, Loki) and the container logs. All three nodes share it, so all three fire together.

## User impact
None yet. At 85% the kubelet starts deleting unused images (`imageGCHighThresholdPercent`). At 90% it **evicts pods** (`nodefs.available<10%`), and Postgres or Prometheus could be evicted. Act before 85%.

## Diagnosis
1. What's using the space?
   ```bash
   colima ssh -- sudo du -xh --max-depth=2 /var/lib | sort -h | tail -15
   colima ssh -- docker system df
   ```
2. PVCs: `make kubectl ARGS="get pvc -A"`. Their capped sizes are Prometheus 2 Gi, Loki 2 Gi and Postgres 2 Gi, but local-path doesn't enforce those caps.
3. Dashboard: Grafana > Student API Platform > Nodes > "Disk /var used %". Is it a slow climb or a jump?

## Mitigation
1. Old images: `colima ssh -- docker image prune -a --filter "until=168h"`. These are images on the VM, not in the cluster's registry.
2. A runaway log or PV: find it with step 1, then fix the writer. Retention is set in `helm/values/kube-prometheus-stack.yaml` (2d / 1.5 GB) and `helm/values/loki.yaml` (72h).
3. Last resort: grow the Colima disk (`colima stop && colima start --disk 80`).

## Verify recovery
"Disk /var used %" is below 80%, and the alert resolves after the next evaluation.

## Escalation
If the disk keeps filling after pruning, something is writing without a limit. Open a postmortem.

## History
- Not injected on a live cluster. Filling 80% of the 98 GiB `/var` means writing about 50 GiB onto the Mac's real disk. The rule is covered by its promtool unit test (fires at 85%, quiet at 50%). See [evidence/ex11](../evidence/ex11/).
