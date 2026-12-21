# Operations

Routine (non-alert) procedures. For alerts, see [runbooks/](runbooks/README.md). Only procedures that have actually been run are listed. Rollback (B3) and backup/restore (B7) are added when they are first run.

All commands run from the repo root in a normal terminal (zsh on macOS; bash on Linux works the same). `make help` lists every target.

## Index
| Procedure | Last run | Duration |
|---|---|---|
| [Start the lab](#start-the-lab) | 2026-12-21 | ~5 min |
| [Stop the lab](#stop-the-lab) | before 2026-12-21 (exact date not recorded) | ~1 min |
| [Open the UIs (Argo CD, Grafana, Prometheus, Alertmanager)](#open-the-uis) | 2026-12-21 | 1 min |
| [Deploy a new version](#deploy-a-new-version) | 2026-12-15 | 5 min 55 s |
| [Test a branch on the cluster](#test-a-branch-on-the-cluster) | 2026-12-21 | ~5 min |
| [Unseal Vault](#unseal-vault) | 2026-12-21 | 10 s |
| [Rebuild the cluster from scratch](#rebuild-the-cluster-from-scratch) | 2026-12-16 | ~10 min |

---

## Start the lab

- **When:** after the Mac restarted, or after `make cluster-stop`.
- **Prerequisites:** Colima, Minikube, kubectl, Helm, jq. `.vault/init.json` exists (from the first bootstrap).
- **Risk:** none. Starting is idempotent.

### Steps
1. `colima start`
   - Expected output ends with `msg=done`. Check it with `colima list`, which should show `Running`, 6 CPUs and 10GiB.
2. `make cluster-up`
   - Expected output: 3 nodes `Ready`, labelled `application`, `database` and `dependent_services`.
3. `make vault-unseal`
   - Expected output: `{"sealed":false,"progress":0}`. Vault always starts sealed.
4. `make argocd-status`
   - Expected output: every Application `Synced` and `Healthy` after 2–5 minutes, with every pod `Running`.

### Verify
- `make postman-k8s` passes 9/9.
- In Prometheus, `/targets` shows everything UP (see [Open the UIs](#open-the-uis)).

### Undo
[Stop the lab](#stop-the-lab).

## Stop the lab

- **When:** end of a session. It frees the Mac's CPU and memory.
- **Risk:** none. Data stays on the PVCs. `PodRestarted` doesn't fire on the next start: it's suppressed for 15 minutes after a kubelet starts.

### Steps
1. `make cluster-stop`
2. `colima stop`, if nothing else on the Mac needs Docker.
3. If you started the CI runner (`~/actions-runner/run.sh`), stop it with Ctrl+C (ADR-0002).

## Open the UIs

- **When:** to look at the system, debug, or take screenshots for evidence.
- **Prerequisites:** the lab is running.
- **Risk:** none. These are read-only port-forwards to your Mac (`127.0.0.1`). Each command keeps running until you press Ctrl+C, so use one terminal tab per UI.

| UI | Command | URL | Login |
|---|---|---|---|
| Argo CD | `make argocd-ui` | http://localhost:8443 | `admin` + the password the command prints |
| Grafana | `make grafana-ui` | http://localhost:3000 | user and password the command prints (from Vault) |
| Prometheus | `make prometheus-ui` | http://localhost:9090 | none |
| Alertmanager | `make alertmanager-ui` | http://localhost:9093 | none |
| The API | `make k8s-port-forward` | http://localhost:8081/healthcheck | none |

### What to look at (and screenshot)
- **Argo CD:** the home page shows 12 Application tiles, all green (Synced + Healthy). Click `root` to see the app-of-apps tree, or click any app to see its resources. Settings → Repositories shows the repo, connected.
- **Grafana:** go to Dashboards → folder **Student API Platform**, which holds six dashboards: Student API, API error logs, Postgres, Nodes, Kubernetes, Endpoints. For logs: Explore → data source Loki → query `{app="student-api"}`.
- **Prometheus:** Status → Targets (every target UP), and Alerts (the 8 Ex 11 rules with their state).
- **Alertmanager:** the home page lists active alerts. Status shows the loaded config with the `slack` receiver.

**Screenshot tips:**
- On macOS, Cmd+Shift+4 then Space captures a window.
- Keep the URL bar and the time picker in the shot.
- Save under `docs/evidence/<exNN>/NN-<what>.png`, under 500 KB (see the [evidence rules](evidence/README.md)).
- Never capture passwords or the Slack webhook.

## Deploy a new version

- **When:** an app change is ready.
- **Prerequisites:** the CI runner is running (`~/actions-runner/run.sh`), and Argo CD tracks `main`.
- **Risk:** a bad image reaches the cluster. Undo it by reverting the bump commit (B3 times it).

### Steps
1. Open a PR with the change and merge it once `ci` passes.
2. CI builds and pushes `sha-<commit>`. The `bump-image-tag` job opens a PR changing `image.tag`, and that PR merges itself.
3. Wait for Argo CD. It polls about every 3 minutes.

### Verify
- `make argocd-status` shows `student-api` at the new revision.
- `make kubectl ARGS="-n student-api get deploy student-api -o jsonpath='{.spec.template.spec.containers[0].image}'"` prints the new `sha-` tag.

### Undo
Revert the bump PR's commit on `main`. Argo CD rolls back to the previous tag.

## Test a branch on the cluster

- **When:** the change touches charts, values or `argocd/`, and you want to see it run before merging.
- **Risk:** the cluster runs unmerged code until you re-point it. If the branch is deleted (on merge), Argo CD loses its source and shows errors.

### Steps
1. Push the branch.
2. `make argocd-bootstrap ARGOCD_REVISION=<branch>`
   - Expected output: it waits until every Application is Healthy, then `deployment "student-api" successfully rolled out`.

### Verify
`make argocd-status` shows the branch's commit in the REVISION column.

### Undo
`make argocd-bootstrap`, with no variable, re-points Argo CD to `main`. **Do this right after the PR merges.**

## Unseal Vault

- **When:** after any Vault pod restart. `PodRestarted` with `component=vault` fires, and Blackbox shows `probe_success{target="vault"} 0`.
- **Prerequisites:** `.vault/init.json`.
- **Risk:** none.

### Steps
1. `make vault-unseal`
   - Expected output: `{"sealed":false,"progress":0}`

### Verify
`make kubectl ARGS="-n vault exec vault-0 -- vault status"` shows `Sealed false`.

## Rebuild the cluster from scratch

- **When:** the cluster is broken beyond repair, or you're proving it can be rebuilt.
- **Risk:** **deletes all data**: the Postgres data, Prometheus and Loki history, and Vault's storage. Vault is re-initialised with new keys, so a new `.vault/init.json` is written. Move the old one aside first.

### Steps
1. `mv .vault/init.json .vault/init.json.old-$(date +%F)`
2. `make cluster-delete && make cluster-up`
3. `make argocd-bootstrap`
   - Expected output: Vault is initialised, unsealed and seeded (DB password, Grafana login, Slack placeholder), then all 12 Applications are Healthy.
4. `make slack-webhook`. The new Vault only has the placeholder.

### Verify
`make argocd-status` is all green, and `make postman-k8s` passes 9/9.

**Last run:** 2026-12-16, for Ex 9 ([evidence/ex09/01](evidence/ex09/01-argocd.md)). Ex 10 and 11 add the observability apps to the same bootstrap, but the full delete → rebuild hasn't been repeated since they were added.
