# Kubernetes cluster (Minikube on Colima)

## How it's set up here

**Script:** [scripts/cluster.sh](../../scripts/cluster.sh), called by `make cluster-up | cluster-status | cluster-stop | cluster-delete`. Why this driver and CNI: [ADR-0004](../adr/0004-minikube-docker-driver-calico.md).

| Setting | Value | Why |
|---|---|---|
| Host VM | Colima (Docker), 6 CPU / 10 GiB | Room for three 3 GB nodes. The Ex 5 Vagrant box can't run at the same time. |
| Minikube | Docker driver, profile `student-api`, Kubernetes `v1.35.1` (pinned) | Nodes are containers. They start in about 2 minutes. |
| Nodes | 3 × 2 CPU / 3 GB | one2n asks for 3 nodes. |
| CNI | Calico (`--cni=calico`) | It enforces NetworkPolicy. The default (kindnet) doesn't, and Part B needs it. |
| Container runtime | Docker (`docker://29.2.1`) | Minikube's Docker driver. It matters for log paths ([observability.md](observability.md)). |

**Node labels.** The script applies them with `kubectl label --overwrite`, so a re-run re-applies them. Workloads pick nodes with `nodeSelector: type=...`.
| Node | Label | Runs |
|---|---|---|
| `student-api` (also the control plane) | `type=application` | API pods, Alloy |
| `student-api-m02` | `type=database` | Postgres |
| `student-api-m03` | `type=dependent_services` | Vault, ESO, CNPG operator, Argo CD, the observability stack |

**Storage.** `local-path` (minikube addon `storage-provisioner-rancher`) is the default StorageClass. `standard` is no longer default. local-path creates the volume on the node where the pod is scheduled (`WaitForFirstConsumer`). The old `standard` class put every volume on the control-plane node and ignored `fsGroup` ([ADR-0006](../adr/0006-helm-cnpg-local-path.md)).

**Project-local kubeconfig.** The cluster lives in `.kube/config` inside the repo (git-ignored). `scripts/cluster.sh` and the [Makefile](../../Makefile) export `KUBECONFIG` to it and pass `--context student-api`. `~/.kube/config` is never written. Plain `kubectl` in your shell still points at whatever it pointed at before. Use `make kubectl ARGS="..."` or `export KUBECONFIG=$PWD/.kube/config` ([ADR-0004](../adr/0004-minikube-docker-driver-calico.md)).

**kubelet `system-reserved`.** Each node is a 3 GiB container, but the kubelet reads the whole VM (~9.7 GiB) and would advertise that. The script passes `--extra-config=kubelet.system-reserved=memory=7200Mi`, so each node advertises ~2.6 GiB. On an existing cluster, `minikube start` writes the flag but the running kubelet keeps the old value. So `cluster-up` restarts any kubelet that still advertises more than 3 GiB ([ADR-0008](../adr/0008-observability-stack.md)).

`cluster-up` order: check tools → create or start → wait for nodes and Calico → fix kubelet reserve → wait again → label nodes → set storage → print status.

## How to verify it works

1. Three nodes, Ready, with labels ([evidence/ex06/01](../evidence/ex06/01-nodes.md)):
   ```bash
   make cluster-status
   ```
   ```text
   NAME              STATUS   ROLES           AGE     VERSION   ...   CONTAINER-RUNTIME   TYPE
   student-api       Ready    control-plane   3m46s   v1.35.1   ...   docker://29.2.1     application
   student-api-m02   Ready    <none>          3m22s   v1.35.1   ...   docker://29.2.1     database
   student-api-m03   Ready    <none>          3m5s    v1.35.1   ...   docker://29.2.1     dependent_services
   ```
2. Calico runs on every node ([evidence/ex06/02](../evidence/ex06/02-calico-netpol.md)):
   ```bash
   make kubectl ARGS="-n kube-system get pods -l k8s-app=calico-node -o wide"
   ```
   Expect 3 `calico-node` pods, `1/1 Running`, one per node. The same evidence shows a default-deny policy blocking a pod that could reach nginx before (`wget: download timed out`).
3. Allocatable memory honours `system-reserved` ([ADR-0008](../adr/0008-observability-stack.md) evidence):
   ```bash
   make kubectl ARGS="describe node student-api-m03"
   ```
   ```text
   Allocatable memory 2787224Ki (~2.66 GiB). Requested 1776Mi (65%), limits 4048Mi (148%).
   ```
4. Your global kubeconfig was not touched ([evidence/ex06/01](../evidence/ex06/01-nodes.md)): a checksum taken before `make cluster-up` still matches (`~/.kube/config: OK`).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Pods on `dependent_services` get OOM-killed (Vault first). The scheduler kept placing pods there. | The kubelet in each node container advertised the whole VM's ~9.7 GiB as allocatable, so the scheduler overcommitted. | `kubelet.system-reserved=memory=7200Mi` in `cluster.sh`, and requests set to measured usage ([ADR-0008](../adr/0008-observability-stack.md), commits `036127f`, `f99cd33`). |
| After `make cluster-up` on an existing cluster, allocatable is still ~9.7 GiB. | `minikube start --extra-config` writes the flag, but the running kubelet keeps the old value. | `cluster.sh` restarts any kubelet over 3 GiB (commit `9377f8a`). By hand: `minikube -p student-api ssh -n <node> -- sudo systemctl restart kubelet`. |
| Every PV lands on the control-plane node; Vault and Postgres needed a root `chown` init container. | Minikube's `standard` hostpath provisioner ignores the pod's node and `fsGroup`. | `local-path` is the default StorageClass ([ADR-0006](../adr/0006-helm-cnpg-local-path.md)). The chown containers are gone. |
| `kubectl get pods` shows a different cluster. | Your shell's kubectl uses `~/.kube/config`, not this project's. | `make kubectl ARGS="..."`, or `export KUBECONFIG=$PWD/.kube/config`. |
| `Docker is not running` from `make cluster-up`. | Colima is stopped. | `colima start --cpu 6 --memory 10`. |

## Known gaps

| Gap | Closed by |
|---|---|
| All three nodes share one VM. CPU and disk metrics are the VM's, so the three nodes always read the same ([ADR-0009](../adr/0009-alerting-rules-dashboards-slack.md)). | [B8](../ROADMAP.md#b8-cloud-iac-and-cost) (EKS) |
| The control-plane node also runs the API (3 nodes, 3 labels). | [B8](../ROADMAP.md#b8-cloud-iac-and-cost) (managed control plane) |
| Memory limits on `dependent_services` add up to ~148% of allocatable. If every pod hits its limit at once, the kernel still OOM-kills one ([ADR-0008](../adr/0008-observability-stack.md)). | No roadmap item yet |
| Calico enforces NetworkPolicy, but no policy is applied to the stack yet. | [B2](../ROADMAP.md#b2-kubernetes-hardening) (default-deny + allows) |
| No node-drain test. | [B6](../ROADMAP.md#b6-break-it-most-valuable-phase) |
