#!/usr/bin/env bash
# one2n Ex 6: 3-node Minikube cluster ("production"), Docker driver, Calico CNI.
#
#   scripts/cluster.sh up       # create (or start) the cluster and label the nodes
#   scripts/cluster.sh status   # nodes with their type= labels
#   scripts/cluster.sh stop     # stop, keep state
#   scripts/cluster.sh delete   # delete the cluster
#
# Uses a project-local kubeconfig (.kube/config in the repo, git-ignored) so it
# never touches ~/.kube/config or its current context. Run project kubectl as
# `make kubectl ARGS=...` or `KUBECONFIG=$PWD/.kube/config kubectl ...`.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export KUBECONFIG="$REPO_ROOT/.kube/config"
export MINIKUBE_IN_STYLE=false

PROFILE="${PROFILE:-student-api}"
K8S_VERSION="${K8S_VERSION:-v1.35.1}"
NODES=3
NODE_CPUS="${NODE_CPUS:-2}"
NODE_MEMORY="${NODE_MEMORY:-3g}"
# Each node is a 3 GiB Docker container, but the kubelet reads the whole Colima
# VM (~9.7 GiB) and would advertise that as allocatable: the scheduler then
# overcommits and the kernel OOM-kills pods instead (Vault, in Ex 10). Reserving
# the difference makes allocatable ~2.6 GiB per node. ADR-0008.
KUBELET_RESERVED="${KUBELET_RESERVED:-kubelet.system-reserved=memory=7200Mi}"

# Node -> one2n label. Minikube names nodes <profile>, <profile>-m02, <profile>-m03.
# (A function, not an associative array: macOS ships bash 3.2.)
node_type() {
  case "$1" in
    "$PROFILE")     echo application ;;
    "$PROFILE-m02") echo database ;;
    "$PROFILE-m03") echo dependent_services ;;
  esac
}

log() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
kc()  { kubectl --context "$PROFILE" "$@"; }

require_tools() {
  local t
  for t in minikube kubectl docker; do
    command -v "$t" >/dev/null 2>&1 || die "$t not found (brew install $t)"
  done
  docker info >/dev/null 2>&1 || die "Docker is not running (colima start --cpu 6 --memory 10)"
}

cluster_exists() {
  local profiles
  profiles=$(minikube profile list -o json 2>/dev/null || true)
  [[ "$profiles" == *"\"Name\":\"$PROFILE\""* ]]
}

create_or_start() {
  mkdir -p "$(dirname "$KUBECONFIG")"
  if cluster_exists; then
    log "cluster $PROFILE exists: starting"
    minikube start -p "$PROFILE" --extra-config="$KUBELET_RESERVED"
    return
  fi
  log "creating $PROFILE: $NODES nodes x ${NODE_CPUS} CPU / ${NODE_MEMORY}, Kubernetes $K8S_VERSION, Calico"
  minikube start -p "$PROFILE" \
    --driver=docker \
    --nodes="$NODES" \
    --cpus="$NODE_CPUS" \
    --memory="$NODE_MEMORY" \
    --kubernetes-version="$K8S_VERSION" \
    --extra-config="$KUBELET_RESERVED" \
    --cni=calico
}

# On an existing cluster, `minikube start --extra-config` writes the flag into
# the kubelet unit but the running kubelet keeps the old allocatable (seen in
# Ex 10). Restart any kubelet still advertising more than 3 GiB.
apply_kubelet_reserved() {
  local node alloc
  for node in "$PROFILE" "$PROFILE-m02" "$PROFILE-m03"; do
    alloc=$(kc get node "$node" -o jsonpath='{.status.allocatable.memory}')
    if [ "${alloc%Ki}" -gt 3145728 ]; then
      log "kubelet on $node advertises $alloc: restarting it to apply $KUBELET_RESERVED"
      minikube -p "$PROFILE" ssh -n "$node" -- sudo systemctl restart kubelet
    fi
  done
}

label_nodes() {
  local node
  for node in "$PROFILE" "$PROFILE-m02" "$PROFILE-m03"; do
    log "label $node type=$(node_type "$node")"
    kc label node "$node" "type=$(node_type "$node")" --overwrite
  done
}

# The default "standard" hostpath provisioner puts every volume on the
# control-plane node and ignores fsGroup. local-path (WaitForFirstConsumer)
# creates the volume on the node the pod is scheduled to (ADR-0006).
storage() {
  log "storage: local-path as default StorageClass"
  minikube -p "$PROFILE" addons enable storage-provisioner-rancher >/dev/null
  kc patch storageclass standard -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}' >/dev/null
  kc patch storageclass local-path -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}' >/dev/null
}

wait_ready() {
  log "waiting for nodes and Calico to be Ready"
  kc wait --for=condition=Ready node --all --timeout=300s
  kc -n kube-system rollout status daemonset/calico-node --timeout=300s
}

status() {
  kc get nodes -L type -o wide
}

main() {
  case "${1:-}" in
    up)     require_tools; create_or_start; wait_ready; apply_kubelet_reserved; wait_ready; label_nodes; storage; status ;;
    status) status ;;
    stop)   minikube stop -p "$PROFILE" ;;
    delete) minikube delete -p "$PROFILE" ;;
    *)      echo "usage: $0 up|status|stop|delete" >&2; exit 2 ;;
  esac
}

main "$@"
