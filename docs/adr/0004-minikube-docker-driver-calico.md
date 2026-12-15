# ADR-0004: Minikube on the Docker driver (Colima 10 GiB) with Calico, and a project-local kubeconfig

- **Status:** Accepted
- **Date:** 2026-12-15
- **Roadmap phase:** one2n Ex 6 (choice carries into Ex 7–11 and Part B)

## Context
one2n Ex 6 asks for a 3-node Minikube cluster treated as production. Ex 10 later puts ArgoCD, Vault, Prometheus, Loki and Grafana on the `dependent_services` node, and Part B (B2, B5) needs NetworkPolicy to be enforced, which minikube's default CNI (kindnet) does not do. Changing the driver or CNI later means rebuilding the cluster.

Constraints, measured on 2026-12-15:
- MacBook Air M-series, 16 GB RAM, ~3.5 GB free with Colima at 6 GiB. 23 GiB disk free.
- Colima (Docker) had 6 GiB / 4 CPU: room for about one 3 GB node.
- No `vfkit` or `qemu` installed; Minikube v1.38.1, kubectl v1.35.4.
- `~/.kube/config` holds 44 work contexts, and its current context is a work GKE cluster. `minikube start` writes to that file and switches the current context by default.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Driver A: Docker driver, Colima resized to 6 CPU / 10 GiB | Minikube's most-used multi-node setup; nodes are containers, start in ~2 min; same Docker the CI runner uses | Colima holds 10 GiB while running; the Ex 5 VM (3 GiB) can't run at the same time; resizing restarts Docker |
| Driver B: vfkit, one macOS VM per node | Colima untouched; real VMs per node | Multi-node needs vmnet networking (sudo helper); less common, more setup failures |
| Driver C: Docker driver, Colima kept at 6 GiB, ~1.8 GB nodes | No resize | Ex 10's observability stack likely won't fit: rebuild later |
| CNI A: Calico (`--cni=calico`) | Enforces NetworkPolicy; built into minikube; lighter | No eBPF features or Hubble |
| CNI B: Cilium | Enforces NetworkPolicy; eBPF; Hubble flow visibility | More memory per node; more moving parts on the Docker driver |
| CNI C (do nothing): kindnet | Default, zero setup | Does not enforce NetworkPolicy; Part B blocked |

## Decision
We will run Minikube on the Docker driver with Colima resized to 6 CPU / 10 GiB (Driver A), 3 nodes × 2 CPU / 3 GB, Kubernetes v1.35.1 pinned, with Calico (CNI A). The cluster lives in a **project-local kubeconfig** (`.kube/config` in the repo, git-ignored): `scripts/cluster.sh` and every `make` target set `KUBECONFIG` to it and pass `--context student-api`, so nothing in this project can act on a work cluster, and `~/.kube/config` is never written.

## Consequences
- Positive: one command (`make cluster-up`) builds a labelled, policy-enforcing cluster; Part B's NetworkPolicy work needs no rebuild; work contexts stay out of reach.
- Negative: 10 GiB is held by Colima while it runs; the Ex 5 box and the cluster can't run together. 9 GB of node limits inside 10 GiB leaves little headroom: Ex 10 may need memory limits tuned or the stack trimmed.
- Negative: plain `kubectl` in a terminal still points at the work cluster. Project commands must go through `make kubectl ARGS=...` or set `KUBECONFIG` explicitly.
- Follow-ups: watch node memory in Ex 10 (`kubectl top nodes` once metrics-server is on); revisit Cilium if B2/B6 need flow visibility.

## Evidence
- `docs/evidence/ex06/01-nodes.md`: 3 nodes Ready with `type=` labels; `~/.kube/config` checksum unchanged after `make cluster-up`.
- `docs/evidence/ex06/02-calico-netpol.md`: a default-deny ingress policy blocks a pod that could reach nginx before it.
