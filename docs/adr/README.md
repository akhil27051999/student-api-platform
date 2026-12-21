# Architecture Decision Records

One decision per file: `NNNN-short-slug.md`, created from [../templates/adr.md](../templates/adr.md). Write it when you make the decision.

| ADR | Decision | Status | Date |
|---|---|---|---|
| [0001](0001-alpine-base-image.md) | python:3.14-alpine as runtime base image | Accepted | 2026-12-06 |
| [0002](0002-self-hosted-runner-public-repo.md) | Self-hosted runner on public repo: push-only triggers + external-contributor approval | Accepted | 2026-12-06 |
| [0003](0003-production-box-deploy.md) | Production box: pull the CI image from GHCR, secrets only on the box, two named API services | Accepted | 2026-12-15 |
| [0004](0004-minikube-docker-driver-calico.md) | Minikube: Docker driver on Colima 10 GiB, Calico CNI, project-local kubeconfig | Accepted | 2026-12-15 |
| [0005](0005-k8s-secrets-vault-eso.md) | In-cluster Vault (standalone, file storage) + ESO with Kubernetes auth; ESO vendored via helm template | Accepted | 2026-12-15 |
| [0006](0006-helm-cnpg-local-path.md) | Helm: own API chart, CloudNativePG for Postgres, vendored chart archives, local-path storage | Accepted | 2026-12-16 |
| [0007](0007-argocd-gitops-release-flow.md) | Argo CD app of apps over vendored charts; CI tag bump via auto-merged PR from a GitHub App | Accepted | 2026-12-16 |
| [0008](0008-observability-stack.md) | kube-prometheus-stack + single-binary Loki + Alloy (not Promtail) + CNPG's exporter; kubelet system-reserved and requests = measured usage | Accepted | 2026-12-22 |
| [0009](0009-alerting-rules-dashboards-slack.md) | Alerts as promtool-tested PrometheusRules in a local chart; Alertmanager → Slack with the webhook from Vault; chart default rules off | Accepted | 2026-12-22 |

Decisions coming up in the roadmap:
- Migrations: where and when they run (phase 1/3/4)
- Local cluster and CNI: kind vs Minikube, Calico vs Cilium (phase 3)
- Secrets: Vault + ESO vs Sealed Secrets / SOPS (phase 6)
