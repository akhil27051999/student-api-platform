# Ex 6 / 02: Calico enforces NetworkPolicy

**Proves:** the CNI chosen in [ADR-0004](../../adr/0004-minikube-docker-driver-calico.md) actually enforces NetworkPolicy, which Part B (B2 default-deny) depends on. A pod reaches nginx before a policy exists and is blocked after a default-deny ingress policy is applied.

Captured 2026-12-15 23:08 IST by Claude, same cluster as [01-nodes.md](01-nodes.md). Throwaway namespace `netpol-test`, deleted at the end. Commands run as `kubectl --context student-api` with the project kubeconfig.

```text
$ kubectl -n kube-system get pods -l k8s-app=calico-node -o wide
NAME               READY  STATUS   NODE
calico-node-5qfxc  1/1    Running  student-api-m02
calico-node-7jpc7  1/1    Running  student-api
calico-node-khzc5  1/1    Running  student-api-m03

$ kubectl create namespace netpol-test; kubectl -n netpol-test run web --image=nginx:1.30-alpine --port=80; kubectl -n netpol-test expose pod web
pod/web condition met

# before any policy:
$ kubectl -n netpol-test run probe --rm -i --restart=Never --image=busybox:1.37 -- sh -c "wget -qO- -T 3 http://web | grep -o \"<title>.*</title>\" || echo BLOCKED"
<title>Welcome to nginx!</title>

# apply default-deny ingress:
$ kubectl apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-ingress
  namespace: netpol-test
spec:
  podSelector: {}
  policyTypes: [Ingress]
EOF
networkpolicy.networking.k8s.io/default-deny-ingress created
$ kubectl -n netpol-test run probe ... (same command)
wget: download timed out
BLOCKED

$ kubectl delete namespace netpol-test
namespace "netpol-test" deleted
```
