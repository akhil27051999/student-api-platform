#!/usr/bin/env python3
"""Generate the Ex 11 Grafana dashboards (make dashboards).

Writes helm/observability-config/dashboards/<uid>.json; the chart turns each
file into a ConfigMap that Grafana's sidecar loads. Edit this script, not the
JSON: panels are short and every query is in one place.

Data source uids are fixed in helm/values/kube-prometheus-stack.yaml
(prometheus, loki). Alert thresholds drawn on panels match
helm/observability-config/values.yaml.
"""
import json
import pathlib

OUT = pathlib.Path(__file__).resolve().parent.parent / "helm/observability-config/dashboards"
PROM = {"type": "prometheus", "uid": "prometheus"}
LOKI = {"type": "loki", "uid": "loki"}

API = 'job="student-api",url_rule!~"|/metrics|/healthcheck"'   # user traffic only; "" drops unlabelled series
DB = 'datname="student_postgres_db"'
# cAdvisor on Minikube's Docker driver only sees pod cgroups: its series carry
# `pod` but no `container` label, so CPU/memory panels select by pod name.
API_PODS = 'namespace="student-api",pod=~"student-api-.*"'
PG_PODS = 'namespace="student-api",pod=~"postgres-cluster-[0-9]+"'


class Layout:
    """Places panels left to right on a 24-column grid, wrapping rows."""

    def __init__(self):
        self.x = self.y = self.row_h = 0
        self.next_id = 1

    def place(self, panel, w, h):
        if self.x + w > 24:
            self.x, self.y, self.row_h = 0, self.y + self.row_h, 0
        panel["gridPos"] = {"x": self.x, "y": self.y, "w": w, "h": h}
        panel["id"] = self.next_id
        self.next_id += 1
        self.x += w
        self.row_h = max(self.row_h, h)
        return panel


def target(expr, legend="", ds=PROM, instant=False):
    t = {"datasource": ds, "expr": expr, "legendFormat": legend, "refId": "ABCDEFGH"[0]}
    if instant:
        t["instant"] = True
    return t


def with_refs(targets):
    for i, t in enumerate(targets):
        t["refId"] = "ABCDEFGH"[i]
    return targets


def thresholds(*steps):
    """steps: (value, color); the first step's value is the base (None)."""
    return {"mode": "absolute", "steps": [{"value": v, "color": c} for v, c in steps]}


def timeseries(title, targets, unit="short", desc="", lines=None, stack=False, ds=PROM):
    defaults = {"unit": unit, "custom": {"fillOpacity": 10, "showPoints": "never", "lineWidth": 1}}
    if stack:
        defaults["custom"]["stacking"] = {"mode": "normal"}
    if lines:   # alert thresholds drawn as lines
        defaults["thresholds"] = thresholds((None, "transparent"), *lines)
        defaults["custom"]["thresholdsStyle"] = {"mode": "line"}
    return {"type": "timeseries", "title": title, "description": desc, "datasource": ds,
            "targets": with_refs(targets), "fieldConfig": {"defaults": defaults, "overrides": []},
            "options": {"legend": {"displayMode": "list", "placement": "bottom"},
                        "tooltip": {"mode": "multi", "sort": "desc"}}}


def stat(title, expr, unit="short", steps=None, desc="", legend=""):
    return {"type": "stat", "title": title, "description": desc, "datasource": PROM,
            "targets": with_refs([target(expr, legend, instant=True)]),
            "fieldConfig": {"defaults": {"unit": unit, "decimals": 1,
                                         "thresholds": thresholds(*(steps or [(None, "green")]))},
                            "overrides": []},
            "options": {"colorMode": "background", "graphMode": "none", "textMode": "value_and_name",
                        "reduceOptions": {"calcs": ["lastNotNull"]}}}


def logs(title, expr, desc=""):
    return {"type": "logs", "title": title, "description": desc, "datasource": LOKI,
            "targets": with_refs([target(expr, ds=LOKI)]),
            "options": {"showTime": True, "wrapLogMessage": True, "sortOrder": "Descending",
                        "enableLogDetails": True}}


def dashboard(uid, title, desc, build):
    lay = Layout()
    panels = [lay.place(p, w, h) for p, w, h in build()]
    return {"uid": uid, "title": title, "description": desc, "tags": ["student-api", "ex11"],
            "timezone": "utc", "schemaVersion": 39, "editable": False, "refresh": "30s",
            "time": {"from": "now-1h", "to": "now"}, "panels": panels}


# ---------------------------------------------------------------- Student API
def student_api():
    q = lambda p: (f'histogram_quantile({p}, sum by (le) '
                   f'(rate(flask_http_request_duration_seconds_bucket{{{API}}}[5m])))')
    # `or vector(0)`: with no 5xx series at all the ratio is 0, not "No data".
    err = (f'100 * (sum(increase(flask_http_request_duration_seconds_count{{{API},status=~"5.."}}[10m])) or vector(0))'
           f' / sum(increase(flask_http_request_duration_seconds_count{{{API}}}[10m]))')
    return [
        (stat("Requests/s (user traffic)", f'sum(rate(flask_http_request_duration_seconds_count{{{API}}}[5m]))',
              "reqps", [(None, "green"), (300, "orange")], "Alert APIRequestRateHigh above 300 for 5m"), 6, 4),
        (stat("5xx, last 10 min", err, "percent", [(None, "green"), (5, "red")],
              "Alert APIErrorRateHigh above 5% (with at least 20 requests)"), 6, 4),
        (stat("p99 latency", q("0.99"), "s", [(None, "green"), (0.5, "orange")], "Alert above 0.5 s for 5m"), 6, 4),
        (stat("API pods scraped", 'sum(up{job="student-api"})', "short", [(None, "red"), (2, "green")]), 6, 4),
        (timeseries("Requests/s by route and status", [target(
            f'sum by (url_rule, status) (rate(flask_http_request_duration_seconds_count{{{API}}}[5m]))',
            "{{status}} {{url_rule}}")], "reqps", stack=True), 12, 8),
        (timeseries("Latency percentiles (all routes)", [
            target(q("0.5"), "p50"), target(q("0.9"), "p90"), target(q("0.95"), "p95"), target(q("0.99"), "p99")],
            "s", "Alert lines: p90 0.1 s, p95 0.25 s, p99 0.5 s",
            lines=[(0.1, "yellow"), (0.25, "orange"), (0.5, "red")]), 12, 8),
        (timeseries("5xx ratio, 10 min window", [target(err, "5xx %")], "percent",
                    lines=[(5, "red")]), 12, 8),
        (timeseries("p95 latency by route", [target(
            f'histogram_quantile(0.95, sum by (le, url_rule) '
            f'(rate(flask_http_request_duration_seconds_bucket{{{API}}}[5m])))', "{{url_rule}}")], "s"), 12, 8),
        (timeseries("CPU per pod", [target(
            f'sum by (pod) (rate(container_cpu_usage_seconds_total{{{API_PODS}}}[5m]))',
            "{{pod}}")], "cores"), 12, 7),
        (timeseries("Memory per pod (limit 256 MiB)", [target(
            f'sum by (pod) (container_memory_working_set_bytes{{{API_PODS}}})',
            "{{pod}}")], "bytes", lines=[(256 * 2**20, "red")]), 12, 7),
    ]


# -------------------------------------------------------------- API error logs
def api_error_logs():
    errors = '{app="student-api"} |~ "ERROR|Traceback|\\" 5[0-9][0-9] "'
    return [
        (timeseries("Error log lines per minute", [
            target('sum by (pod) (count_over_time({app="student-api"} |~ "ERROR|Traceback" [1m]))', "{{pod}}", LOKI)],
            "short", "Application ERROR lines and tracebacks (Loki)", ds=LOKI), 12, 7),
        (timeseries("5xx responses per minute (access log)", [
            target('sum by (pod) (count_over_time({app="student-api"} |~ "\\" 5[0-9][0-9] " [1m]))', "{{pod}}", LOKI)],
            "short", "From gunicorn's access log, independent of /metrics", ds=LOKI), 12, 7),
        (logs("Errors: ERROR, tracebacks, 5xx", errors), 24, 12),
        (logs("Warnings (rejected input, 4xx causes)", '{app="student-api"} |= "WARNING"'), 24, 8),
        (logs("All API logs, probes excluded",
              '{app="student-api"} != "kube-probe" != "Blackbox-Exporter" != "Prometheus/"'), 24, 10),
    ]


# -------------------------------------------------------------------- Postgres
def postgres():
    return [
        (stat("Exporter up", "min(cnpg_collector_up)", "short", [(None, "red"), (1, "green")]), 4, 4),
        (stat("Postgres uptime", "time() - max(cnpg_pg_postmaster_start_time)", "s",
              [(None, "orange"), (600, "green")], "Under 10 min = restarted recently (PodRestarted)"), 5, 4),
        (stat("Connections", "sum(cnpg_backends_total)", "short"), 5, 4),
        (stat("DB size", f"sum(cnpg_pg_database_size_bytes{{{DB}}})", "bytes"), 5, 4),
        (stat("Deadlocks, last 1h", f"sum(increase(cnpg_pg_stat_database_deadlocks{{{DB}}}[1h]))", "short",
              [(None, "green"), (1, "red")]), 5, 4),
        (timeseries("Connections by state and user", [
            target("sum by (state, usename) (cnpg_backends_total)", "{{usename}} {{state}}")], stack=True), 12, 8),
        (timeseries("Transactions/s", [
            target(f"sum(rate(cnpg_pg_stat_database_xact_commit{{{DB}}}[5m]))", "commit"),
            target(f"sum(rate(cnpg_pg_stat_database_xact_rollback{{{DB}}}[5m]))", "rollback")], "ops"), 12, 8),
        (timeseries("Rows/s", [
            target(f"sum(rate(cnpg_pg_stat_database_tup_{op}{{{DB}}}[5m]))", op)
            for op in ("fetched", "inserted", "updated", "deleted")], "rps"), 12, 8),
        (timeseries("Buffer cache hit ratio", [target(
            f"sum(rate(cnpg_pg_stat_database_blks_hit{{{DB}}}[5m])) / (sum(rate(cnpg_pg_stat_database_blks_hit{{{DB}}}[5m]))"
            f" + sum(rate(cnpg_pg_stat_database_blks_read{{{DB}}}[5m])))", "hit ratio")], "percentunit"), 12, 8),
        (timeseries("Longest open transaction / waiting backends", [
            target("max(cnpg_backends_max_tx_duration_seconds)", "longest transaction (s)"),
            target("sum(cnpg_backends_waiting_total)", "backends waiting on a lock")],
            "short", "A lock held by a long transaction shows here first, then as API latency"), 12, 8),
        (timeseries("Postgres pod CPU and memory", [
            target(f'sum(rate(container_cpu_usage_seconds_total{{{PG_PODS}}}[5m]))', "CPU (cores)"),
            target(f'sum(container_memory_working_set_bytes{{{PG_PODS}}}) / 2^30', "memory (GiB)")]), 12, 8),
    ]


# ----------------------------------------------------------------------- Nodes
def nodes():
    vm_cpu = '(1 - avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m]))) * 100'
    disk = ('(1 - node_filesystem_avail_bytes{mountpoint="/var",fstype="ext4"} '
            '/ node_filesystem_size_bytes{mountpoint="/var",fstype="ext4"}) * 100')
    return [
        (timeseries("CPU busy % (node-exporter: the shared Colima VM)", [target(vm_cpu, "{{instance}}")], "percent",
                    "All three nodes are containers on one 6-vCPU VM, so the lines overlap. Alert NodeCPUHigh at 80% for 10m.",
                    lines=[(80, "red")]), 12, 8),
        (timeseries("Disk /var used % (the VM's disk)", [target(disk, "{{instance}}")], "percent",
                    "Alert NodeDiskUsageHigh at 80%; kubelet image GC at 85%, eviction at 90%.",
                    lines=[(80, "red")]), 12, 8),
        (timeseries("CPU used by pods, per node", [target(
            'sum by (node) (rate(container_cpu_usage_seconds_total{pod!=""}[5m]))', "{{node}}")],
            "cores", "Each node container has 2 CPUs"), 12, 8),
        (timeseries("Memory: pods' working set vs allocatable, per node", [
            target('sum by (node) (container_memory_working_set_bytes{pod!=""})', "used {{node}}"),
            target('kube_node_status_allocatable{resource="memory"}', "allocatable {{node}}")], "bytes",
            "Allocatable is ~2.6 GiB after kubelet system-reserved (ADR-0008)"), 12, 8),
        (timeseries("Load average (VM)", [target("node_load1", "1m {{instance}}"),
                                          target("node_load5", "5m {{instance}}")]), 12, 7),
        (timeseries("Network per node (eth0)", [
            target('rate(node_network_receive_bytes_total{device="eth0"}[5m])', "rx {{instance}}"),
            target('-rate(node_network_transmit_bytes_total{device="eth0"}[5m])', "tx {{instance}}")], "Bps"), 12, 7),
    ]


# ------------------------------------------------------------------ Kubernetes
def kubernetes():
    started = 'time() - kube_pod_container_state_started{{namespace="{ns}"{extra}}}'
    return [
        (stat("Pods not Running", 'sum(kube_pod_status_phase{phase!~"Running|Succeeded"})', "short",
              [(None, "green"), (1, "red")]), 6, 4),
        (stat("Container restarts, last 1h", "sum(increase(kube_pod_container_status_restarts_total[1h]))", "short",
              [(None, "green"), (1, "orange")]), 6, 4),
        (stat("Deployments not fully available",
              "count(kube_deployment_status_replicas_available < kube_deployment_spec_replicas) or vector(0)", "short",
              [(None, "green"), (1, "red")]), 6, 4),
        (stat("Memory requested on dependent_services",
              'sum(kube_pod_container_resource_requests{resource="memory",node="student-api-m03"})'
              ' / sum(kube_node_status_allocatable{resource="memory",node="student-api-m03"}) * 100', "percent",
              [(None, "green"), (80, "orange"), (95, "red")]), 6, 4),
        (timeseries("Pods by namespace (Running)", [target(
            'sum by (namespace) (kube_pod_status_phase{phase="Running"})', "{{namespace}}")], stack=True), 12, 8),
        (timeseries("Container restarts (1h window) by pod", [target(
            "topk(10, sum by (namespace, pod) (increase(kube_pod_container_status_restarts_total[1h]))) > 0",
            "{{namespace}}/{{pod}}")]), 12, 8),
        (timeseries("Time since container start: Postgres, Vault, Argo CD", [
            target(started.format(ns="student-api", extra=',container="postgres"'), "postgres {{pod}}"),
            target(started.format(ns="vault", extra=',container="vault"'), "vault {{pod}}"),
            target(started.format(ns="argocd", extra=""), "argocd {{pod}}")], "s",
            "Under 10 minutes = PodRestarted fires (except in the first 15 min after a kubelet start)",
            lines=[(600, "red")]), 12, 8),
        (timeseries("Deployments: available vs desired replicas", [
            target("kube_deployment_status_replicas_available", "available {{namespace}}/{{deployment}}"),
            target("kube_deployment_spec_replicas", "desired {{namespace}}/{{deployment}}")]), 12, 8),
        (timeseries("Memory requests vs allocatable, per node", [
            target('sum by (node) (kube_pod_container_resource_requests{resource="memory"})', "requested {{node}}"),
            target('sum by (node) (kube_pod_container_resource_limits{resource="memory"})', "limits {{node}}"),
            target('kube_node_status_allocatable{resource="memory"}', "allocatable {{node}}")], "bytes"), 24, 8),
    ]


# -------------------------------------------------------------------- Blackbox
def blackbox():
    return [
        (stat("Uptime over the time range", "avg by (target) (avg_over_time(probe_success[$__range])) * 100",
              "percent", [(None, "red"), (99, "orange"), (99.9, "green")], legend="{{target}}"), 24, 4),
        (timeseries("Probe success (1 = up)", [target("probe_success", "{{target}}")], "short"), 12, 7),
        (timeseries("Probe duration", [target("probe_duration_seconds", "{{target}}")], "s",
                    "Whole probe: DNS + connect + request, from the Blackbox exporter pod"), 12, 7),
        (timeseries("Probe phases", [target("sum by (target, phase) (probe_http_duration_seconds)",
                                            "{{target}} {{phase}}")], "s", stack=True), 12, 7),
        (timeseries("HTTP status code", [target("probe_http_status_code", "{{target}}")], "short"), 12, 7),
    ]


DASHBOARDS = [
    ("student-api", "Student API", "Requests, errors and latency from /metrics (Ex 11 alerts drawn as lines)",
     student_api),
    ("api-error-logs", "API error logs", "Loki: the API's errors, tracebacks and 5xx access-log lines",
     api_error_logs),
    ("postgres", "Postgres (CloudNativePG)", "CNPG's built-in exporter: connections, transactions, cache, locks",
     postgres),
    ("nodes", "Nodes", "node-exporter (the shared VM) and per-node pod usage from cAdvisor", nodes),
    ("kubernetes", "Kubernetes", "kube-state-metrics: pods, restarts, deployments, requests vs allocatable",
     kubernetes),
    ("blackbox", "Endpoints (Blackbox)", "Uptime and latency of the API, Argo CD and Vault from inside the cluster",
     blackbox),
]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for uid, title, desc, build in DASHBOARDS:
        path = OUT / f"{uid}.json"
        path.write_text(json.dumps(dashboard(uid, title, desc, build), indent=1) + "\n")
        print(f"wrote {path.relative_to(OUT.parent.parent.parent)}")


if __name__ == "__main__":
    main()
