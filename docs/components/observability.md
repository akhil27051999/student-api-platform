# Observability (Prometheus, Grafana, Loki, Alloy, Blackbox)

Metrics, logs and probes for the platform. Alert rules and dashboards are in [alerting.md](alerting.md). Why these tools and these sizes: [ADR-0008](../adr/0008-observability-stack.md).

## How it's set up here

Five Argo CD Applications in namespace `observability`:
| Application | Wave | Chart (vendored) | Values | Runs on |
|---|---|---|---|---|
| `prometheus-crds` | 1 | CRDs from `kube-prometheus-stack` 96.3.0 | none | cluster-scoped |
| `kube-prometheus-stack` | 3 | `kube-prometheus-stack` 96.3.0 | [kube-prometheus-stack.yaml](../../helm/values/kube-prometheus-stack.yaml) | `dependent_services`; node-exporter on every node |
| `loki` | 3 | `grafana/loki` 7.7.0 (Loki 3.6.20) | [loki.yaml](../../helm/values/loki.yaml) | `dependent_services` |
| `alloy` | 3 | `grafana/alloy` 1.17.0 | [alloy.yaml](../../helm/values/alloy.yaml) | `application` only (DaemonSet) |
| `blackbox-exporter` | 3 | `prometheus-blackbox-exporter` 12.1.1 | [blackbox-exporter.yaml](../../helm/values/blackbox-exporter.yaml) | `dependent_services` |

The CRDs have their own Application in wave 1, so CNPG's PodMonitor (wave 2) can be created.

**Prometheus** (kube-prometheus-stack)
- Scrape and rule evaluation every 30s. Retention 2 days or 1500MB, on a 2Gi PVC.
- It selects **every** ServiceMonitor, PodMonitor, Probe and PrometheusRule in the cluster, not only its own release's (the four `*SelectorNilUsesHelmValues: false`).
- Off on purpose: controller-manager, scheduler, etcd and kube-proxy. Minikube binds them to 127.0.0.1 inside the node, so they would be DOWN forever.
- Scraped: API server; kubelet, cAdvisor and probes on all 3 nodes; node-exporter on all 3; kube-state-metrics; CoreDNS; Prometheus, Grafana and the operator; Postgres (CNPG PodMonitor, [postgres.md](postgres.md)); the API (ServiceMonitor, [api.md](api.md)); the 3 Blackbox probes.
- The operator's admission webhooks are off. Rules are checked with promtool instead.
- The chart's ~150 default alert rules are off ([ADR-0009](../adr/0009-alerting-rules-dashboards-slack.md)). Alertmanager is on ([alerting.md](alerting.md)).

**Grafana** (in kube-prometheus-stack)
- Admin login from Vault: `admin.existingSecret: grafana-admin`, synced by ESO from `secret/observability/grafana` ([secrets-vault-eso.md](secrets-vault-eso.md)). Never the chart's default password.
- Persistence **off**. Data sources and dashboards come only from Git. Anything changed in the UI is lost on restart.
- Data sources: Prometheus (default, uid `prometheus`) and Loki (uid `loki`, `http://loki.observability.svc:3100`). The Ex 10 evidence shows exactly these two. Since Ex 11 Alertmanager is on, and the values no longer turn off the chart's Alertmanager data source, so Grafana probably lists a third one. Not captured yet.
- The chart's ~25 default dashboards are off (~150–200 MiB). The sidecar loads our dashboards from ConfigMaps labelled `grafana_dashboard=1`, into the folder named by their `grafana_folder` annotation.

**Loki**: single binary, 1 replica, filesystem storage on a 2Gi local-path PVC, schema v13 (tsdb), retention 72h. No gateway, caches, canary or MinIO. Auth off (single tenant).

**Alloy** (Promtail's successor; Promtail is end of life since 2026-03-02, [ADR-0008](../adr/0008-observability-stack.md)). It ships **only the API's logs**:
- DaemonSet on the `application` node only.
- Discovers pods in namespace `student-api` with label `app.kubernetes.io/name=student-api`, on its own node. Postgres is in the same namespace but has another label, so it is never read.
- Adds labels `namespace`, `pod`, `container`, `app`.
- Mounts `/var/log` **and** `/var/lib/docker/containers`, and parses with `stage.docker`. With the Docker runtime, `/var/log/pods/*/0.log` are symlinks into the Docker directory, and lines are Docker JSON.

**Blackbox exporter**: module `http_2xx` (5s timeout, IPv4). One ServiceMonitor per target, every 30s:
| Target | URL |
|---|---|
| `student-api` | `http://student-api.student-api.svc/healthcheck` |
| `argocd` | `http://argocd-server.argocd.svc/healthz` |
| `vault` | `http://vault.vault.svc:8200/v1/sys/health` (200 only when unsealed and active) |

**Sizing** (requests = measured working set; [ADR-0008](../adr/0008-observability-stack.md)):
| Component | Request | Limit |
|---|---|---|
| Prometheus | 384Mi | 640Mi |
| Grafana | 192Mi | 384Mi |
| Grafana sidecars | 96Mi | 192Mi |
| Loki | 160Mi | 384Mi |
| Alertmanager | 32Mi | 96Mi |

**Access** (port-forwards from the [Makefile](../../Makefile)):
| Command | URL |
|---|---|
| `make prometheus-ui` | http://localhost:9090 (`/targets`) |
| `make grafana-ui` | http://localhost:3000. Prints the admin user and password from Secret `grafana-admin` first. |
| `make alertmanager-ui` | http://localhost:9093 |

## How to verify it works

All outputs below are from [evidence/ex10/01](../evidence/ex10/01-targets.md) and [ex10/02](../evidence/ex10/02-loki.md).

1. Pods on their nodes: `make argocd-status | grep observability`. Expect Alloy (`2/2`), Blackbox, Grafana (`3/3`), kube-state-metrics, the operator, 3 node-exporters, `loki-0` (`2/2`) and `prometheus-...-0` (`2/2`), all Running.
2. Every target UP. Run `make prometheus-ui`, then:
   ```bash
   curl -s 'localhost:9090/api/v1/targets?state=active' | jq -r '.data.activeTargets[] | "\(.health) \(.scrapePool)"'
   ```
   In Ex 10: **23 of 23** `up`, `lastError` empty. The API's own ServiceMonitor came in Ex 11 and adds one more.
3. Probes healthy. PromQL `probe_success`:
   ```text
   {target="argocd",...}       1
   {target="student-api",...}  1
   {target="vault",...}        1
   ```
4. Grafana data sources. Run `make grafana-ui`, then `curl -s -u $ADMIN localhost:3000/api/datasources/uid/<uid>/health`:
   ```text
   loki: {"status":"OK","message":"Data source successfully connected."}
   prometheus: {"status":"OK","message":"Successfully queried the Prometheus API."}
   ```
5. Only API logs in Loki. Loki label values through Grafana:
   ```text
   namespace: ["student-api"]
   app:       ["student-api"]
   container: ["api","migrate","wait-for-db"]
   ```
   In Grafana Explore → Loki, `{app="student-api"}` shows the API's lines within seconds of a request.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Loki stays empty; Alloy finds the pods but reads nothing. | Docker runtime: the pod log files are symlinks into `/var/lib/docker/containers/`, which wasn't mounted. Lines are Docker JSON, not CRI. | Mount both paths and use `stage.docker` (commit `4c27197`). |
| Grafana's dashboard/data-source sidecars OOM-killed. | At 96Mi. They load every dashboard ConfigMap at start-up (~100 MB RSS). | Sidecar limit 192Mi (commit `1b13291`). |
| Pods on `dependent_services` OOM-killed, Vault first, after the stack was added. | The kubelet advertised the whole VM's memory, so the node was overcommitted. | kubelet `system-reserved`, requests = measured usage, default dashboards off ([cluster.md](cluster.md), commits `036127f`, `f99cd33`, `9377f8a`). |
| A dead "Alertmanager" data source in Grafana (Ex 10). | The chart adds it by default, but Alertmanager was off then. | It was turned off in Ex 10 (commit `c9d62dd`). Alertmanager is on since Ex 11. |
| `count(up)` is 21, but `/targets` shows 23. | The three Blackbox ServiceMonitors scrape one exporter pod and produce identical `up` series. | Use `probe_success`, which has a `target` label ([evidence/ex10/01](../evidence/ex10/01-targets.md)). |
| Controller-manager, scheduler, etcd, kube-proxy DOWN. | Bound to 127.0.0.1 in Minikube. | Their scrape jobs are off. |
| CPU/memory panels empty for `container="api"`. | cAdvisor on the Docker driver exposes pod cgroups only: no `container` label. | Select by `pod` (commit `df54c6d`). |

## Known gaps

| Gap | Closed by |
|---|---|
| Short retention: Prometheus 2 days, Loki 72h. Too short for a 30-day SLO window. | [B4](../ROADMAP.md#b4-slos) |
| Nothing is HA: one Prometheus, Loki, Grafana. | No roadmap item yet |
| Grafana is reachable only by port-forward; no Ingress or TLS. | [B2](../ROADMAP.md#b2-kubernetes-hardening) |
| No control-plane metrics apart from the API server, kubelet, cAdvisor and CoreDNS. | No roadmap item yet |
| API logs are plain text, so Loki can't filter on fields or a request ID. | [B2](../ROADMAP.md#b2-kubernetes-hardening) |
| No dead-man's switch: if Prometheus or Alertmanager dies, nothing says so. | [B4](../ROADMAP.md#b4-slos) / [B6](../ROADMAP.md#b6-break-it-most-valuable-phase) ([ADR-0009](../adr/0009-alerting-rules-dashboards-slack.md) follow-up) |
| Requests must be re-measured each time something is added to `dependent_services` (65% of memory already requested). | No roadmap item yet |
