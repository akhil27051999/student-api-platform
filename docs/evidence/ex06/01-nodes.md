# Ex 6 / 01: 3-node cluster with `type=` labels

**Proves:** a 3-node Minikube cluster runs on Kubernetes v1.35.1, every node is Ready, and each node has its one2n label: `type=application`, `type=database`, `type=dependent_services`. The cluster uses a project-local kubeconfig and left `~/.kube/config` unchanged.

Captured 2026-12-15 23:10 IST by Claude (run on Akhil's machine at his request), from `make cluster-up` on branch `feat/ex06-minikube`. Minikube v1.38.1, Docker driver on Colima (6 CPU / 10 GiB), Calico CNI, 3 nodes × 2 CPU / 3 GB ([ADR-0004](../../adr/0004-minikube-docker-driver-calico.md)).

```text
$ make cluster-status
NAME              STATUS   ROLES           AGE     VERSION   INTERNAL-IP    EXTERNAL-IP   OS-IMAGE                         KERNEL-VERSION      CONTAINER-RUNTIME   TYPE
student-api       Ready    control-plane   3m46s   v1.35.1   192.168.49.2   <none>        Debian GNU/Linux 12 (bookworm)   6.8.0-117-generic   docker://29.2.1     application
student-api-m02   Ready    <none>          3m22s   v1.35.1   192.168.49.3   <none>        Debian GNU/Linux 12 (bookworm)   6.8.0-117-generic   docker://29.2.1     database
student-api-m03   Ready    <none>          3m5s    v1.35.1   192.168.49.4   <none>        Debian GNU/Linux 12 (bookworm)   6.8.0-117-generic   docker://29.2.1     dependent_services

$ make kubectl ARGS="get nodes --show-labels" | grep -o "^[^ ]*\|type=[a-z_]*"   # trimmed to name + type label
student-api      type=application
student-api-m02  type=database
student-api-m03  type=dependent_services

$ for t in application database dependent_services; do kubectl get nodes -l type=$t -o name; done
node/student-api
node/student-api-m02
node/student-api-m03

$ docker ps --filter name=^student-api --format "{{.Names}}  {{.Status}}"   # the 3 nodes are containers in Colima
student-api-m03  Up 3 minutes
student-api-m02  Up 3 minutes
student-api  Up 4 minutes

$ colima list
PROFILE    STATUS     ARCH       CPUS    MEMORY    DISK     RUNTIME    ADDRESS
default    Running    aarch64    6       10GiB     40GiB    docker     

# global kubeconfig untouched by the cluster:
$ KUBECONFIG= kubectl config current-context; shasum -a 256 -c kubeconfig.before
<work GKE context, unchanged>
~/.kube/config: OK
```

**Notes**
- The control-plane node is also the `application` node: with 3 nodes and one2n's 3 labels, one worker can't be spared for the control plane. Workloads pick nodes by `type=` (nodeSelector/affinity, Ex 7), not by role.
- Labels are applied by `scripts/cluster.sh` (`kubectl label --overwrite`), so re-running `make cluster-up` re-applies them.
