# ADR-0008: Observability with kube-prometheus-stack, single-binary Loki and Alloy (not Promtail), sized to measured usage

- **Status:** Accepted
- **Date:** 2026-12-22 (decisions made on 2026-12-16 while building the branch; written up afterwards)
- **Roadmap phase:** one2n Ex 10

## Context
one2n Ex 10 needs the following:
- Prometheus, Loki and Grafana in an `observability` namespace on the `dependent_services` node.
- Promtail shipping **only application logs** to Loki.
- A Postgres exporter, and Blackbox probes of the API, Argo CD and Vault.
- kube-state-metrics and node metrics.
- Grafana data sources for Prometheus and Loki.
- Everything in Git and deployed by Argo CD (ADR-0007).

Constraints:
- Each Minikube node is a 3 GiB Docker container on a 10 GiB Colima VM (ADR-0004). The `dependent_services` node already runs Vault, ESO, the CNPG operator and Argo CD.
- Charts are vendored with checksums (ADR-0006).
- The container runtime is Docker, so `/var/log/pods/*/0.log` are symlinks into `/var/lib/docker/containers/`, and log lines are Docker JSON, not CRI.
- Minikube binds the controller-manager, scheduler, etcd and kube-proxy metrics to 127.0.0.1 inside the node.

Facts found while building the branch:
- The kubelet in each node container reads the **whole VM's** memory (~9.7 GiB) and advertises it as allocatable. The scheduler then placed the observability stack on `dependent_services` as if it had room, and the kernel OOM-killed pods instead. Vault was killed first.
- Two pods ran out of memory at their first limits:
  - **Grafana's dashboard and data-source sidecars** were OOM-killed at 96Mi, because they load every dashboard ConfigMap at start-up (~100 MB RSS).
  - **Vault** was OOM-killed at 256Mi, because its cgroup also holds the `vault status` readiness-probe processes, which pile up when the node is slow.
- The chart's ~25 default dashboards cost ~150–200 MiB across Grafana and its sidecars.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Metrics A: kube-prometheus-stack (operator, Prometheus, Grafana, kube-state-metrics, node-exporter) | One chart covers four Ex 10 items; ServiceMonitor/PodMonitor/PrometheusRule CRDs are what CNPG and Ex 11 already expect | Large chart; many defaults to turn off on a small node |
| Metrics B: separate Prometheus, Grafana, kube-state-metrics and node-exporter charts | Smaller pieces | Scrape config written by hand; no CRDs, so CNPG's PodMonitor can't be used |
| Logs A: Promtail, as one2n names it | Matches the brief word for word | End of life since 2026-03-02: no more support or updates, and Grafana says users "must migrate to Alloy" (sources in Evidence) |
| Logs B: Grafana Alloy | Promtail's supported successor; same Kubernetes discovery and relabelling, plus a Docker stage | Different config language (River); a reviewer expecting Promtail has to read this ADR |
| Loki A: single binary, filesystem storage on a local-path PVC | One pod, ~150 MiB | No HA, no object storage, retention limited by a 2 Gi disk |
| Loki B: simple-scalable with MinIO | Closer to production | Five or more pods plus MinIO; doesn't fit next to Vault on 3 GiB |
| Postgres exporter A: CNPG's built-in exporter (`monitoring.enabled`, :9187) with a PodMonitor | No extra Deployment or credentials; CNPG maintains the queries | Not the standalone `postgres_exporter` one2n may expect; metric names are `cnpg_*` |
| Postgres exporter B: `prometheus-postgres-exporter` chart | The classic exporter | A second DB credential from Vault, plus another pod on a full node |
| Control plane A: scrape controller-manager, scheduler, etcd and kube-proxy | Complete control-plane metrics | They're bound to 127.0.0.1 in Minikube, so they'd show DOWN permanently unless each component is reconfigured |
| Control plane B: turn those four scrape jobs off | "All UP" means something | No control-plane metrics apart from the API server, kubelet, cAdvisor and CoreDNS |
| Capacity A: kubelet `system-reserved` sized to hide the rest of the VM, and pod requests set to measured usage | The scheduler sees the real ~2.6 GiB per node, and pods that don't fit stay Pending instead of being OOM-killed | Numbers have to be re-measured when the stack changes; `minikube start` on an existing cluster doesn't apply the flag without restarting the kubelet |
| Capacity B: leave allocatable at the VM size and rely on limits | Nothing to tune | This is what OOM-killed Vault |

## Decision
We use **Metrics A, Logs B, Loki A, Postgres exporter A, Control plane B and Capacity A**.

**Argo CD apps.** Four new child Applications are added to `argocd/apps`, all at sync wave 3:
- `kube-prometheus-stack`
- `loki`
- `alloy`
- `blackbox-exporter`

The Prometheus CRDs get their own Application, `prometheus-crds`, at wave 1. CNPG's PodMonitor (wave 2) needs those CRDs to exist first.

**Placement.** Every component is pinned to `type: dependent_services` with two exceptions. Alloy runs as a DaemonSet on `type: application`, where the API pods are. node-exporter runs on every node.

**Scraping.** Prometheus selects every ServiceMonitor, PodMonitor, Probe and rule in the cluster, not only the ones from its own release.

**Grafana.** The admin login comes from Vault through ESO (role `observability`). Persistence is off, so data sources (and the Ex 11 dashboards) live in Git. The chart's default dashboards are off. Alertmanager is off until Ex 11.

**Log shipping.** Alloy discovers only pods in namespace `student-api` with label `app.kubernetes.io/name=student-api` on its own node. It mounts both `/var/log` and `/var/lib/docker/containers`, and parses lines with `stage.docker`.

**Capacity.** `scripts/cluster.sh` sets `kubelet.system-reserved=memory=7200Mi`, which leaves ~2.6 GiB allocatable per node. It also restarts any kubelet still advertising more than 3 GiB. Requests are set to measured working sets, and limits leave headroom:

| Component | Request | Limit |
|---|---|---|
| Prometheus | 384Mi | 640Mi |
| Grafana | 192Mi | 384Mi |
| Grafana sidecars | 96Mi | 192Mi |
| Loki | 160Mi | 384Mi |
| Argo CD controller | 352Mi | 512Mi (unchanged) |
| Vault | 128Mi (unchanged) | 384Mi |

## Consequences
- **Positive:** all 23 configured targets are UP. Blackbox reports `probe_success` 1 for the API, Argo CD and Vault. Loki holds only `student-api` streams. See [evidence/ex10](../evidence/ex10/).
- **Positive:** the scheduler now refuses work the node can't hold. The `dependent_services` node has 65% of its memory requested, so the next addition shows up as a Pending pod, not an OOM kill.
- **Negative:** retention is short: 2 days or 1.5 GB for Prometheus, 72 h for Loki. That's enough for Ex 10 and Ex 11 fault injection, but not for the 30-day SLO window planned in Part B.
- **Negative:** nothing on this node is highly available. Prometheus, Loki, Grafana and Vault each run as a single pod, and Grafana loses any UI-made change on restart. That's deliberate, but it means only what's in Git survives.
- **Negative:** memory limits on `dependent_services` add up to ~148% of allocatable. Requests are honest, but if every pod hits its limit at once the kernel still OOM-kills one.
- **Negative:** the three Blackbox ServiceMonitors produce identical `up` series, so `count(up)` is 21, not 23. Use `probe_success`, which carries `target`, for per-endpoint health and alerts.
- **Negative:** the tool deviates from the brief (Alloy, not Promtail; CNPG's exporter, not `postgres_exporter`). The reasons are recorded here, and the roadmap wording has to match.
- **Follow-ups:**
  - Ex 11: Alertmanager, dashboards from Git, and alert rules checked with `promtool`.
  - Part B: longer retention, or remote storage, for SLOs.
  - Re-measure requests whenever a component is added to `dependent_services`.

## Evidence
- Promtail's end of life, from Grafana's docs (read on 2026-12-22):
  - [Loki docs, Promtail agent](https://grafana.com/docs/loki/latest/send-data/promtail/): "Promtail is end of life (EOL) as of March 2, 2026." "No future support or updates will be provided." "All future feature development will occur in Grafana Alloy."
  - [Alloy docs, Migrate from Promtail](https://grafana.com/docs/alloy/latest/set-up/migrate/from-promtail/): "Promtail reached end of life (EOL) on March 2, 2026 and is no longer maintained." "If you are currently using Promtail, you must migrate to Alloy."
- [evidence/ex10/01-targets.md](../evidence/ex10/01-targets.md): 23/23 targets UP, `probe_success`, `cnpg_collector_up`, and Grafana data-source health.
- [evidence/ex10/02-loki.md](../evidence/ex10/02-loki.md): Loki label values limited to `student-api`, and Postman traffic queried through Grafana.
- `kubectl describe node student-api-m03` on 2026-12-22:
  - Allocatable memory is 2787224Ki (~2.66 GiB).
  - Requested memory is 1776Mi (65%) and limits total 4048Mi (148%).
- Commits on `feat/ex10-observability`:
  - `1b13291`: Grafana sidecars OOM-killed at 96Mi.
  - `4c27197`: Alloy and the Docker runtime log paths.
  - `036127f`, `f99cd33`, `9377f8a`: kubelet `system-reserved` and requests set to measured usage.
  - `5fec1bc`: Vault 384Mi.
