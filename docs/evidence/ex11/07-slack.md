# Ex 11 / 07: Real alerts in Slack: Postgres pod deleted → PodRestarted → #alerts, firing and resolved

**Proves:**
- **End to end:** a real fault (the Postgres pod deleted) fires `PodRestarted{component="postgres", severity="critical"}`. Alertmanager posts it to Slack through the webhook that Vault holds, which ESO syncs into the Secret Alertmanager mounts. Slack accepts it, and the message appears in `#alerts`.
- **Resolved is posted too:** once the restart window passes, a green `RESOLVED` message follows, with the start and resolve times.
- **No failed sends:** across both runs, Slack sends went from 7 to 11 and failures stayed at 7. The 7 failures are all from before the real webhook was stored.
- **The first real message found two defects, now fixed** (commit `df2659b`). Run 1's RESOLVED message and run 2 show the fix:
  - the notification preview (also the phone push text) was a dump of labels, including pod IPs and uids;
  - the description covered Postgres, Vault and Argo CD in one sentence, whichever restarted.

Captured 2026-12-22 (UTC) by Claude (run on Akhil's machine at Akhil's request), on branch `feat/ex11-dashboards-alerts`. Screenshot by Akhil.

## Screenshot
![#alerts: run 1 FIRING (before the fix) and RESOLVED (after)](07-slack.png)

[`07-slack.png`](07-slack.png) is Akhil's screenshot, cropped to the `#alerts` pane. It shows run 1:
- **1:16 AM IST, FIRING.** Sent before the fix, so its description covers all three components.
- **1:29 AM IST, RESOLVED.** Rendered after `df2659b` was live, so it shows the Postgres-only description. The Activity preview Akhil saw for it read `[RESOLVED] PodRestarted (postgres)`, which shows the `fallback` fix working.

Run 2 (FIRING and RESOLVED, both in the fixed format) is proven by the text captures below, not by a screenshot.

## Webhook in place
```text
$ vault kv metadata get secret/observability/alertmanager      # via scripts/vault.sh's root-token wrapper
current_version: 2   updated: 2026-12-22T19:41:15Z            # v1 = placeholder seeded by make vault-setup
$ kubectl -n observability get externalsecret alertmanager-slack
alertmanager-slack   SecretStore   vault   1m   SecretSynced   True
$ secret webhook-url shape check (URL not printed)
https://hooks.slack.com/services/T…  (team / bot / token segments present)
```
The first attempts at `make slack-webhook` stored nothing: the hidden prompt had received text that wasn't a webhook URL, and `scripts/vault.sh` refused it. Vault stayed at version 1, so the placeholder was still in use. The check worked as intended. Because the input is hidden, the rejection was easy to miss.

## Timeline
```text
run 1 inject: 2026-12-22T19:44:51Z kubectl -n student-api delete pod postgres-cluster-1
run 2 inject: 2026-12-22T20:00:38Z kubectl -n student-api delete pod postgres-cluster-1   (rules/config at df2659b)

$ promql (range, 15 s steps): sum(alertmanager_notifications_total{integration="slack"}): first sample at each new value
2026-12-22T19:40:00Z  7
2026-12-22T19:47:00Z  8      # run 1 FIRING
2026-12-22T20:00:30Z  9      # run 1 RESOLVED
2026-12-22T20:06:30Z  10     # run 2 FIRING
2026-12-22T20:11:30Z  11     # run 2 RESOLVED
$ promql: sum(alertmanager_notifications_failed_total{integration="slack"})
7 before run 1, 7 after run 2
$ kubectl logs alertmanager-0 --since=30m | grep -ci "notify failed"
0
```

| Time (UTC) | Event |
|---|---|
| 19:44:51 | Run 1 fault: Postgres pod deleted. CloudNativePG recreates it; API pods don't restart. |
| 19:45:34 | `PodRestarted{component="postgres"}` firing (**43 s** after the fault) and active in Alertmanager, receiver `slack` |
| ≤19:47:00 | FIRING sent and accepted (30 s `group_wait`; the counter is scraped every 30 s) |
| 19:53:54 | Fix `df2659b` committed and pushed. Argo CD syncs the rule and Alertmanager config from this branch (Synced, Healthy by 19:54). |
| 19:55:04 | Resolved: the container is older than the 10-minute window |
| ≤20:00:30 | RESOLVED sent (next 5 m `group_interval` tick) |
| 20:00:38 | Run 2 fault: Postgres pod deleted again |
| 20:01:04 | Firing again (**26 s**), now with the Postgres-only description |
| ≤20:06:30 | FIRING sent, about **5 minutes** after firing, not 30 s. See below. |
| ~20:10:40 | Resolved |
| ≤20:11:30 | RESOLVED sent |

```text
$ curl -s localhost:9090/api/v1/alerts      # run 2, 2026-12-22T20:06:06Z
firing  PodRestarted  component=postgres severity=critical  pod=postgres-cluster-1  since=2026-12-22T20:01:04.85652806Z
    description: API requests fail until Postgres is back; CloudNativePG recreates the pod.
$ curl -s localhost:9093/api/v2/alerts
active  PodRestarted  component=postgres  startsAt=2026-12-22T20:01:04.856Z  receivers=slack
```

## Defects the first message showed (fixed in `df2659b`)
| Seen in Slack | Cause | Fix |
|---|---|---|
| The Activity preview read `[FIRING:1] PodRestarted postgres (postgres http 10.244.135.101:8080 kube-state-metrics … 3c509103-…`. This is also the phone push text. | `slack_configs` had no `fallback`, so Alertmanager used its default: every common label. | `fallback` = the message title. Run 2's preview: `[RESOLVED] PodRestarted (postgres)`. |
| A Postgres alert said "Postgres restart: … Vault restart: Vault is SEALED … Argo CD restart: …" | One static `description` for all three components | A template with one sentence per component. Promtool tests now assert all three (`make rules-check`: SUCCESS). |

## The 5-minute delay on run 2's FIRING
Run 2 started firing about a minute after run 1's RESOLVED was sent, and both alerts share the group key `{alertname="PodRestarted", component="postgres"}`. Its FIRING went out about 5 minutes after it started firing, not after the 30 s `group_wait`. The likely cause is that Alertmanager still held run 1's aggregation group, so the new alert waited for that group's next 5 m `group_interval` tick. **Effect:** when the same alert fires again shortly after resolving, Slack can lag by up to 5 minutes. For a restart alert this is acceptable. Lowering `group_interval` would shorten the lag, but it would also send more messages for alerts that stay active, so it stays at 5m. This explanation was not confirmed in Alertmanager's debug logs.

## Not proven here
- The runbook link in each message points at `main`, so it returns 404 until #23 merges.
