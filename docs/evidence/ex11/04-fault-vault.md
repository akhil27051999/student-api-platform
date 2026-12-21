# Ex 11 / 04: Fault: Vault pod deleted → PodRestarted (critical) fires in 18 s and reaches Alertmanager

**Proves:**
- **Fires fast, routes correctly:** a real fault (Vault's pod deleted, so it comes back **sealed**) fires `PodRestarted` with `component=vault, severity=critical` 18 seconds after injection. Alertmanager receives it and sends it to the `slack` receiver.
- **Template works:** Alertmanager rendered the Slack message and posted it to Slack. Slack rejected it only because the webhook is still the placeholder (see "Slack" below).
- **Recovery is visible:** the Blackbox probe shows Vault down, then up again after `make vault-unseal`.

Captured 2026-12-21 (UTC) by Claude (run on Akhil's machine at Akhil's request), on branch `feat/ex11-dashboards-alerts`.

## Timeline
```text
inject: 2026-12-21T20:32:46Z kubectl -n vault delete pod vault-0
pod "vault-0" deleted from vault namespace
NAME      READY   STATUS    RESTARTS   AGE
vault-0   0/1     Running   0          32s
{"sealed":true,"initialized":true}
recover: 2026-12-21T20:34:53Z make vault-unseal
{"sealed":false,"progress":0}

$ promql: probe_success{target="vault"}      # Blackbox, every 30 s
2026-12-21T20:29:32Z  1
2026-12-21T20:30:02Z  1
2026-12-21T20:30:32Z  1
2026-12-21T20:31:02Z  1
2026-12-21T20:31:32Z  1
2026-12-21T20:32:02Z  1
2026-12-21T20:32:32Z  1
2026-12-21T20:33:02Z  0
2026-12-21T20:33:32Z  0
2026-12-21T20:34:02Z  0
2026-12-21T20:34:32Z  0
2026-12-21T20:35:02Z  0
2026-12-21T20:35:32Z  1
2026-12-21T20:36:02Z  1
2026-12-21T20:36:32Z  1
```

| Time (UTC) | Event |
|---|---|
| 20:32:46 | Fault: `kubectl -n vault delete pod vault-0` |
| 20:33:02 | Blackbox: `probe_success{target="vault"}` = 0. The new pod is sealed, so `/v1/sys/health` returns 503. |
| 20:33:04 | `PodRestarted{component="vault"}` firing in Prometheus and active in Alertmanager (**18 s** after the fault) |
| 20:34:06 | Alertmanager sends the Slack notification. Slack rejects the placeholder URL. |
| 20:34:53 | Recovery: `make vault-unseal` |
| 20:35:32 | `probe_success{target="vault"}` = 1 |

## What Prometheus and Alertmanager held
```text
$ date -u; 2026-12-21T20:34:41Z
$ curl -s localhost:9090/api/v1/alerts | jq ...      # Prometheus: alerts and their state
firing  PodRestarted  component=argocd severity=warning  pod=argocd-application-controller-0 instance=10.244.135.123:8080 since=2026-12-21T20:31:04Z value=320.86
firing  PodRestarted  component=vault severity=critical  pod=vault-0 instance=10.244.135.123:8080 since=2026-12-21T20:33:04Z value=69.86

$ curl -s localhost:9093/api/v2/alerts | jq ...      # Alertmanager: what it received
active  PodRestarted  component=vault  startsAt=2026-12-21T20:33:04Z  receivers=slack
    summary: vault: vault-0/vault restarted 9.856s ago
active  PodRestarted  component=argocd  startsAt=2026-12-21T20:31:04Z  receivers=slack
    summary: argocd: argocd-application-controller-0/application-controller restarted 5m 20s ago

$ promql: alertmanager_notifications_total / _failed_total {integration="slack"}
alertmanager_notifications_total{integration="slack"}  2
alertmanager_notifications_failed_total{integration="slack"}  2
```

The `argocd` alert in the same output is a second, unplanned detection. `make argocd-bootstrap` had just re-run Argo CD's Helm upgrade, which recreated `argocd-application-controller-0` at 20:28:44Z, and `PodRestarted` caught that too.

## Slack: rendered and sent, rejected by Slack (placeholder webhook)
```text
$ make kubectl ARGS="-n observability logs alertmanager-kube-prometheus-stack-alertmanager-0 -c alertmanager" | grep Notify
level=ERROR msg="Notify failed" receiver=slack integration=slack[0] aggrGroup="{}:{alertname=\"PodRestarted\", component=\"vault\"}" reason=clientError
  err="slack/slack[0]: notify retry canceled due to unrecoverable error after 1 attempts: channel \"\": received an error response from Slack: <!doctype html>..."
```
The error comes back from Slack itself. A message-template error would fail inside Alertmanager, before any request was sent. The webhook is still the placeholder seeded by `make vault-setup`. The Slack-message proof (evidence 07) needs `make slack-webhook` first: see the [evidence index](../README.md#ex-11-dashboards-and-alerts).
