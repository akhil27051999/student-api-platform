# Alerting and dashboards (rules, Alertmanager → Slack, Grafana dashboards)

Decisions: [ADR-0009](../adr/0009-alerting-rules-dashboards-slack.md). One runbook per alert: [docs/runbooks/](../runbooks/README.md).

## How it's set up here

**Chart [helm/observability-config/](../../helm/observability-config/)**, Argo CD Application `observability-config`, wave 4, namespace `observability`.
| File | What |
|---|---|
| [values.yaml](../../helm/observability-config/values.yaml) | **Every threshold, with its reason next to it.** Change numbers here, not in the template. |
| [templates/rules.yaml](../../helm/observability-config/templates/rules.yaml) | One PrometheusRule `student-api-platform`, 3 groups (`node`, `student-api`, `platform-restarts`), 8 rules. |
| [tests/rules_test.yaml](../../helm/observability-config/tests/rules_test.yaml) | promtool unit tests: each alert fires on a fault and stays quiet without it. The tests also check the exact summary text and `runbook_url`. |
| [templates/dashboards.yaml](../../helm/observability-config/templates/dashboards.yaml) | One ConfigMap per `dashboards/*.json`, labelled `grafana_dashboard=1`, folder "Student API Platform". |
| [dashboards/](../../helm/observability-config/dashboards/) | Generated JSON. Edit [scripts/dashboards.py](../../scripts/dashboards.py), then `make dashboards`. |

**Alerts** (full table with reasons: [runbooks/README.md](../runbooks/README.md)):
| Alert | Fires when | Severity |
|---|---|---|
| `NodeCPUHigh` | VM CPU > 80% for 10m | warning |
| `NodeDiskUsageHigh` | `/var` > 80% for 5m | warning |
| `APIErrorRateHigh` | 5xx > 5% over 10m, with at least 20 requests | critical |
| `APILatencyHigh` | p90 > 0.1 s, p95 > 0.25 s, p99 > 0.5 s, for 5m (one rule per quantile) | warning |
| `APIRequestRateHigh` | > 300 req/s for 5m | warning |
| `PodRestarted` | A Postgres, Vault or Argo CD container started < 10 min ago. Silent for 15 min after any kubelet start. | critical (Postgres, Vault), warning (Argo CD) |

- API thresholds come from a load test on this cluster: ~570 req/s saturation, p99 111 ms at saturation ([evidence/ex11/02](../evidence/ex11/02-capacity.md)).
- API alerts count user traffic only: `url_rule!~"/metrics|/healthcheck"`.
- `PodRestarted` uses `kube_pod_container_state_started`, so it catches both an in-place restart and a recreated pod.
- Each alert carries annotations `summary`, `description`, `threshold`, `runbook_url` and `dashboard`.

**The chart's default rules are off** (`defaultRules.create: false` in [kube-prometheus-stack.yaml](../../helm/values/kube-prometheus-stack.yaml)). ~150 alerts with no runbook would page, and several can never be right on Minikube.

**Alertmanager** (in kube-prometheus-stack; [values](../../helm/values/kube-prometheus-stack.yaml) under `alertmanager:`)
- One receiver, `slack`. `send_resolved: true`.
- `group_by: [alertname, component, quantile]`, `group_wait: 30s`, `group_interval: 5m`, `repeat_interval: 4h`. The three per-node CPU alerts become one message.
- The webhook URL is a **file**: `api_url_file: /etc/alertmanager/secrets/alertmanager-slack/webhook-url`. It comes from Secret `alertmanager-slack`, synced by ESO from Vault `secret/observability/alertmanager` every 1m ([secrets-vault-eso.md](secrets-vault-eso.md)).
- Template `slack.tmpl`: title `[FIRING:n] <alert> (<component>) p<quantile>`; color by status and severity; body with summary, description, severity, start (and resolve) time in UTC, threshold, runbook and dashboard.

**Make targets**
| Target | What it does |
|---|---|
| `make rules-check` | [scripts/check-rules.sh](../../scripts/check-rules.sh): renders the PrometheusRule with `helm template`, then runs `promtool check rules` and `promtool test rules` in `quay.io/prometheus/prometheus:v3.17.0` (the cluster's Prometheus version). |
| `make slack-webhook` | Prompts for the Slack incoming-webhook URL (not echoed), stores it in Vault over stdin, and forces the ExternalSecret to re-sync. Only `https://hooks.slack.com/services/...` is accepted. |
| `make dashboards` | Regenerates the dashboard JSON from `scripts/dashboards.py`. |
| `make alertmanager-ui` / `make grafana-ui` | Port-forwards to :9093 / :3000. |

**Dashboards** (folder "Student API Platform"): Student API, API error logs (Loki), Postgres (CloudNativePG), Nodes, Kubernetes, Endpoints (Blackbox).

## How to verify it works

1. Rules are valid and every test passes ([evidence/ex11/01](../evidence/ex11/01-rules-tests.md)):
   ```bash
   make rules-check
   ```
   ```text
   Checking rules.yaml
     SUCCESS: 8 rules found
   Processing test file: rules_test.yaml
     SUCCESS
   ```
2. A real fault reaches Alertmanager. Vault fault ([evidence/ex11/04](../evidence/ex11/04-fault-vault.md)): delete `vault-0`, then open `make alertmanager-ui` or query its API:
   ```text
   active  PodRestarted  component=vault  startsAt=2026-12-21T20:33:04Z  receivers=slack
       summary: vault: vault-0/vault restarted 9.856s ago
   ```
   It fired 18 s after the fault. Recover with `make vault-unseal`.
3. CPU fault ([evidence/ex11/05](../evidence/ex11/05-fault-cpu.md)): pending at 20:41:47, firing at 20:51:47 (exactly `for: 10m`), three alerts in **one** Slack notification, resolved after the load stopped.
4. Is Slack delivery working? PromQL:
   ```text
   alertmanager_notifications_total{integration="slack"}         5
   alertmanager_notifications_failed_total{integration="slack"}  5
   ```
   Today every notification fails, because the webhook is the placeholder. After `make slack-webhook`, `failed_total` should stop rising.
5. Dashboards load and their panels return data. In Grafana, open the folder "Student API Platform". All six dashboards load. The only empty panels are error/restart panels when nothing failed ([evidence/ex11/03](../evidence/ex11/03-dashboards.md)).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Alertmanager log: `Notify failed ... reason=clientError ... received an error response from Slack`. `alertmanager_notifications_failed_total` rises. | The webhook in Vault is the placeholder seeded by `make vault-setup`. The error comes from Slack, so the template rendered fine. | `make slack-webhook` ([evidence/ex11/04](../evidence/ex11/04-fault-vault.md)). |
| `rate()` on API metrics is noise; API alerts can't be trusted. | `/metrics` is per gunicorn worker (scrapes return 218, 218, 119, 119…). | PR #22 (`fix/api-metrics-multiprocess`), not merged. Until then the API alerts are unit-tested only ([api.md](api.md)). |
| CPU/memory panels empty. | cAdvisor on the Docker driver has no `container` label. | Panels select by pod (commit `df54c6d`). |
| The 5xx stat showed "No data" instead of 0. | No 5xx series existed yet. | `or vector(0)` (commit `df54c6d`). |
| `PodRestarted` for `argocd` after `make argocd-bootstrap`. | The bootstrap's Helm upgrade recreated the Argo CD controller. | Expected; resolves after 10 min ([evidence/ex11/04](../evidence/ex11/04-fault-vault.md)). |
| `make rules-check` can't see the rendered file in Docker. | Colima shares only `$HOME` with containers, not `$TMPDIR`. | The script writes to `.tmp/rules` inside the repo (comment in `check-rules.sh`). |
| A 4-loop CPU fault peaked at 77% and didn't fire. | Below the 80% threshold. | A 5-loop fault reached 90% ([evidence/ex11/05](../evidence/ex11/05-fault-cpu.md)). |

## Known gaps

| Gap | Closed by |
|---|---|
| No Slack message from a real alert yet (needs `make slack-webhook`). | [Roadmap Ex 11](../ROADMAP.md#ex-11-dashboards-and-alerts) (open) |
| API alerts are not fault-injected on the cluster (needs #22 merged and deployed). Until #22, the deployed image labels requests by `path`, not `url_rule`, so the `url_rule!~` filter doesn't exclude `/metrics` or `/healthcheck`. | [Roadmap Ex 11](../ROADMAP.md#ex-11-dashboards-and-alerts) (open) |
| No Watchdog / dead-man's switch. | [B4](../ROADMAP.md#b4-slos) / [B6](../ROADMAP.md#b6-break-it-most-valuable-phase) |
| Static thresholds from one measurement on a near-empty table. | [B4](../ROADMAP.md#b4-slos) (burn-rate alerts) |
| `NodeDiskUsageHigh` is unit-tested only. Filling `/var` to 80% means ~50 GiB on the Mac's disk. | No roadmap item yet |
| CPU and disk alerts fire once per node, because the 3 nodes share one VM (grouped into one message). | [B8](../ROADMAP.md#b8-cloud-iac-and-cost) |
| The `dashboard` annotation is a name, not a URL (no Ingress for Grafana). | [B2](../ROADMAP.md#b2-kubernetes-hardening) |
| `runbook_url` points at `blob/main/docs/runbooks/`. The runbooks exist only on this branch until it merges. | Merge of Ex 11 ([roadmap](../ROADMAP.md#ex-11-dashboards-and-alerts)) |
