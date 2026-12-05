# Runbooks

One file per alert, named exactly after the alert: `<AlertName>.md`, created from [../templates/runbook.md](../templates/runbook.md).
Every alert rule must set `annotations.runbook_url` to its file. An alert without a runbook doesn't get merged.

| Alert | Runbook | `runbook_url` set? |
|---|---|---|
| | | |

Before writing a runbook, name the user impact. If there is none, the alert should probably be a ticket, not a page.
