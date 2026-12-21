# Ex 10 / 01: Prometheus scrapes every target, all UP

**Proves:** the observability stack (Prometheus, Grafana, Loki, Alloy, Blackbox exporter, kube-state-metrics, node-exporter) runs in the `observability` namespace. Everything except the two per-node DaemonSets runs on the `dependent_services` node. Prometheus has **23 of 23** active targets UP with no scrape errors. Those targets cover the API server, kubelet and cAdvisor on all three nodes, node-exporter on all three nodes, kube-state-metrics, CoreDNS, the Postgres exporter, and Blackbox probes of the API, Argo CD and Vault. Grafana has Prometheus and Loki as data sources, and both pass Grafana's health check.

Captured 2026-12-21 (UTC) by Claude (run on Akhil's machine at Akhil's request) on branch `feat/ex10-observability`. Argo CD tracks the branch, and every Application is at commit `5fec1bc`. The cluster is the same one as in Ex 9, stopped and started again, not rebuilt.

Text output instead of a screenshot of `/targets`: it comes from the same API the page uses (`/api/v1/targets`) and is searchable.

## Stack deployed by Argo CD, pods on their labelled nodes

```text
$ kubectl get nodes -L type      # node -> one2n label
NAME              STATUS   ROLES           AGE    VERSION   TYPE
student-api       Ready    control-plane   6d1h   v1.35.1   application
student-api-m02   Ready    <none>          6d1h   v1.35.1   database
student-api-m03   Ready    <none>          6d1h   v1.35.1   dependent_services

$ make argocd-status
APP                     WAVE     SYNC     HEALTH    REVISION
alloy                   3        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
blackbox-exporter       3        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
cnpg                    1        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
external-secrets        1        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
kube-prometheus-stack   3        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
loki                    3        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
postgres                2        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
prometheus-crds         1        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
root                    <none>   Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
student-api             2        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d
vault                   0        Synced   Healthy   5fec1bc2e647bfc13b779f83881ef5d524108e3d

$ make argocd-status | grep observability      # columns trimmed: NAMESPACE NAME READY STATUS NODE
NAMESPACE          NAME                                                               READY   STATUS    NODE
observability      alloy-vzlch                                                        2/2     Running   5d14h
observability      blackbox-exporter-prometheus-blackbox-exporter-5c8ffb764c-fqsxm    1/1     Running   5d14h
observability      kube-prometheus-stack-grafana-6f6c59fb68-rkjjg                     3/3     Running   5d14h
observability      kube-prometheus-stack-kube-state-metrics-7749c749cc-2p2g2          1/1     Running   5d14h
observability      kube-prometheus-stack-operator-5bb79468df-r6gsd                    1/1     Running   5d14h
observability      kube-prometheus-stack-prometheus-node-exporter-7mx8l               1/1     Running   5d14h
observability      kube-prometheus-stack-prometheus-node-exporter-8ncvv               1/1     Running   5d14h
observability      kube-prometheus-stack-prometheus-node-exporter-g5vsq               1/1     Running   5d14h
observability      loki-0                                                             2/2     Running   5d13h
observability      prometheus-kube-prometheus-stack-prometheus-0                      2/2     Running   5d13h
```

Alloy runs only on the `application` node (`student-api`), because that's where the API pods are. node-exporter runs on every node, because node metrics have to be collected on the node itself. Everything else is on `student-api-m03` (`dependent_services`).

## Prometheus targets

```text
$ make prometheus-ui &      # port-forward :9090
$ curl -s 'localhost:9090/api/v1/targets?state=active' | jq ...      # health, scrape pool, URL
up  student-api/postgres-cluster-cluster-podmonitor/0                                http://10.244.46.133:9187/metrics
up  observability/blackbox-exporter-prometheus-blackbox-exporter-argocd/0            http://10.244.135.125:9115/probe?module=http_2xx&target=http%3A%2F%2Fargocd-server.argocd.svc%2Fhealthz
up  observability/blackbox-exporter-prometheus-blackbox-exporter-student-api/0       http://10.244.135.125:9115/probe?module=http_2xx&target=http%3A%2F%2Fstudent-api.student-api.svc%2Fhealthcheck
up  observability/blackbox-exporter-prometheus-blackbox-exporter-vault/0             http://10.244.135.125:9115/probe?module=http_2xx&target=http%3A%2F%2Fvault.vault.svc%3A8200%2Fv1%2Fsys%2Fhealth
up  observability/kube-prometheus-stack-apiserver/0                                  https://192.168.49.2:8443/metrics
up  observability/kube-prometheus-stack-coredns/0                                    http://10.244.64.148:9153/metrics
up  observability/kube-prometheus-stack-grafana/0                                    http://10.244.135.87:3000/metrics
up  observability/kube-prometheus-stack-kube-state-metrics/0                         http://10.244.135.123:8080/metrics
up  observability/kube-prometheus-stack-kubelet/0                                    https://192.168.49.2:10250/metrics
up  observability/kube-prometheus-stack-kubelet/0                                    https://192.168.49.3:10250/metrics
up  observability/kube-prometheus-stack-kubelet/0                                    https://192.168.49.4:10250/metrics
up  observability/kube-prometheus-stack-kubelet/1                                    https://192.168.49.2:10250/metrics/cadvisor
up  observability/kube-prometheus-stack-kubelet/1                                    https://192.168.49.3:10250/metrics/cadvisor
up  observability/kube-prometheus-stack-kubelet/1                                    https://192.168.49.4:10250/metrics/cadvisor
up  observability/kube-prometheus-stack-kubelet/2                                    https://192.168.49.2:10250/metrics/probes
up  observability/kube-prometheus-stack-kubelet/2                                    https://192.168.49.3:10250/metrics/probes
up  observability/kube-prometheus-stack-kubelet/2                                    https://192.168.49.4:10250/metrics/probes
up  observability/kube-prometheus-stack-operator/0                                   http://10.244.135.83:8080/metrics
up  observability/kube-prometheus-stack-prometheus-node-exporter/0                   http://192.168.49.2:9100/metrics
up  observability/kube-prometheus-stack-prometheus-node-exporter/0                   http://192.168.49.3:9100/metrics
up  observability/kube-prometheus-stack-prometheus-node-exporter/0                   http://192.168.49.4:9100/metrics
up  observability/kube-prometheus-stack-prometheus/0                                 http://10.244.135.80:9090/metrics
up  observability/kube-prometheus-stack-prometheus/1                                 http://10.244.135.80:8080/metrics
```

All 23 targets are `up`, and `lastError` is empty for every one of them. Each target's last scrape was between 20:00:47Z and 20:01:14Z.

```text
$ promql: count(up == 1)
{}  21

$ promql: count(up == 0)
(empty)

$ promql: count(up)
{}  21

$ promql: count by (job) (up)
{job="kubelet"}  9
{job="node-exporter"}  3
{job="coredns"}  1
{job="kube-prometheus-stack-grafana"}  1
{job="kube-prometheus-stack-prometheus"}  2
{job="kube-state-metrics"}  1
{job="apiserver"}  1
{job="blackbox-exporter-prometheus-blackbox-exporter"}  1
{job="kube-prometheus-stack-operator"}  1
{job="student-api/postgres-cluster-cluster-podmonitor"}  1
```

`count(up)` is 21, not 23. The three Blackbox ServiceMonitors scrape the same exporter pod and produce identical `up` label sets (no `target` label), so their three `up` series overlap. Per-target health is in `probe_success`, which does carry `target`. That's the metric to alert on in Ex 11, not `up`.

## Blackbox probes and the Postgres exporter

```text
$ promql: probe_success
{target="argocd",instance="http://argocd-server.argocd.svc/healthz",...}  1
{target="student-api",instance="http://student-api.student-api.svc/healthcheck",...}  1
{target="vault",instance="http://vault.vault.svc:8200/v1/sys/health",...}  1

$ promql: probe_http_status_code
{target="argocd",instance="http://argocd-server.argocd.svc/healthz",...}  200
{target="student-api",instance="http://student-api.student-api.svc/healthcheck",...}  200
{target="vault",instance="http://vault.vault.svc:8200/v1/sys/health",...}  200

$ promql: cnpg_collector_up
{cluster="postgres-cluster",container="postgres",endpoint="metrics",instance="10.244.46.133:9187",job="student-api/postgres-cluster-cluster-podmonitor",namespace="student-api",pod="postgres-cluster-1"}  1
```

A Blackbox target being `up` only means the exporter answered Prometheus. `probe_success 1` with HTTP 200 means the endpoint itself is healthy. For Vault, `/v1/sys/health` returns 200 only when Vault is initialised, unsealed and active, so a sealed Vault would show `probe_success 0`.

## Not scraped, on purpose

The controller-manager, scheduler, etcd and kube-proxy targets are turned off in `helm/values/kube-prometheus-stack.yaml`. Minikube binds their metrics ports to 127.0.0.1 inside the node, so Prometheus can't reach them and they would show DOWN permanently. "All UP" here means all of the targets that are configured.

## Grafana data sources

```text
$ make grafana-ui &      # port-forward :3000, admin login from Vault via ESO (not shown)
$ curl -s -u $ADMIN localhost:3000/api/health
{"database":"ok","version":"13.4.0"}

$ curl -s -u $ADMIN localhost:3000/api/datasources | jq ...      # name, uid, type, url, isDefault
Loki	loki	loki	http://loki.observability.svc:3100	false
Prometheus	prometheus	prometheus	http://kube-prometheus-stack-prometheus.observability:9090/	true

$ curl -s -u $ADMIN localhost:3000/api/datasources/uid/<uid>/health
loki: {"status":"OK","message":"Data source successfully connected."}
prometheus: {"status":"OK","message":"Successfully queried the Prometheus API."}
```
