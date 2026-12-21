# Components

One page per component: how it is set up in this repo, how to check it works, problems already hit, and known gaps. Rules for these pages: [STRUCTURE.md](../STRUCTURE.md).

| Page | Covers |
|---|---|
| [api.md](api.md) | Flask app, gunicorn image, `/metrics`, logging, the `helm/student-api` chart (init containers, ServiceMonitor). |
| [ci-release.md](ci-release.md) | GitHub Actions `ci.yaml`, the self-hosted runner, GHCR `sha-` tags, the tag-bump PR through a GitHub App. |
| [cluster.md](cluster.md) | 3-node Minikube on Colima, Calico, node labels, local-path storage, project kubeconfig, kubelet `system-reserved`. |
| [secrets-vault-eso.md](secrets-vault-eso.md) | Vault (standalone, manual unseal), `scripts/vault.sh`, ESO, SecretStores and ExternalSecrets for the DB, Grafana and Slack. |
| [postgres.md](postgres.md) | CloudNativePG operator and cluster, the built-in exporter and PodMonitor. |
| [argocd.md](argocd.md) | Argo CD install, bootstrap manifests, app of apps, sync waves, testing a branch with `ARGOCD_REVISION`. |
| [observability.md](observability.md) | kube-prometheus-stack, Grafana, Loki, Alloy, Blackbox exporter, sizing and access. |
| [alerting.md](alerting.md) | Alert rules and their tests, dashboards, Alertmanager → Slack, `make rules-check`, `make slack-webhook`. |
