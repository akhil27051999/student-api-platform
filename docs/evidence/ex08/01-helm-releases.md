# Ex 8 / 01: The whole stack runs from Helm

**Proves:** all five components are Helm releases (`helm list -A`), every pod runs on the node its label says, the ExternalSecret syncs from Vault, and the CloudNativePG cluster is healthy. Nothing from the Ex 7 manifests is left in the cluster.

Captured 2026-12-16 by Claude (run on Akhil's machine at his request) on branch `feat/ex08-helm`, cluster from Ex 6 (`make cluster-up`). Commands run against the project kubeconfig (`--context student-api`). The Ex 7 resources were deleted first (`kubectl delete -f k8s/...`) except PVC `vault/data-vault-0`, so the chart's `vault-0` reused Vault's data: it came up `initialized: true` and unsealed with the existing key in `.vault/init.json`. The old Postgres PVC was deleted; CloudNativePG created a new database (test rows from Ex 7 are gone).

`make helm-deploy` was then run a second time on the live stack: every step succeeded and every release moved to revision 2 with no changes to the pods, so the target is safe to re-run.

## Releases and pods

```text
helm --kube-context student-api list -A
NAME            	NAMESPACE       	REVISION	UPDATED                             	STATUS  	CHART                  	APP VERSION
cnpg            	cnpg-system     	2       	2026-12-16 00:07:24.21148 +0530 IST 	deployed	cloudnative-pg-0.30.0  	1.31.0     
external-secrets	external-secrets	2       	2026-12-16 00:07:20.109258 +0530 IST	deployed	external-secrets-2.15.0	v2.15.0    
postgres        	student-api     	2       	2026-12-16 00:07:28.050777 +0530 IST	deployed	cluster-0.9.0          	           
student-api     	student-api     	2       	2026-12-16 00:07:27.258079 +0530 IST	deployed	student-api-0.1.0      	1.0.0      
vault           	vault           	2       	2026-12-16 00:07:16.547391 +0530 IST	deployed	vault-0.35.0           	2.2.2      
kubectl --context student-api get pods -n student-api -o wide
NAME                          READY   STATUS    RESTARTS   AGE     IP              NODE              NOMINATED NODE   READINESS GATES
postgres-cluster-1            1/1     Running   0          6m38s   10.244.46.135   student-api-m02   <none>           <none>
student-api-cc5cbb785-6gqds   1/1     Running   0          6m48s   10.244.64.138   student-api       <none>           <none>
student-api-cc5cbb785-rx7ph   1/1     Running   0          6m48s   10.244.64.137   student-api       <none>           <none>
kubectl --context student-api get pods -n vault -o wide
NAME      READY   STATUS    RESTARTS   AGE     IP              NODE              NOMINATED NODE   READINESS GATES
vault-0   1/1     Running   0          8m12s   10.244.135.81   student-api-m03   <none>           <none>
kubectl --context student-api get pods -n external-secrets -o wide
NAME                                                READY   STATUS    RESTARTS   AGE     IP              NODE              NOMINATED NODE   READINESS GATES
external-secrets-5b88fb97d8-47d49                   1/1     Running   0          7m41s   10.244.135.83   student-api-m03   <none>           <none>
external-secrets-cert-controller-64988b5448-8zf5t   1/1     Running   0          7m41s   10.244.135.84   student-api-m03   <none>           <none>
external-secrets-webhook-5d5d4887cd-79t6h           1/1     Running   0          7m41s   10.244.135.82   student-api-m03   <none>           <none>
kubectl --context student-api get pods -n cnpg-system -o wide
NAME                                  READY   STATUS    RESTARTS   AGE     IP              NODE              NOMINATED NODE   READINESS GATES
cnpg-cloudnative-pg-b7d9df6b9-9p4rp   1/1     Running   0          7m15s   10.244.135.85   student-api-m03   <none>           <none>
kubectl --context student-api -n student-api get secretstore,externalsecret,cluster
NAME                                    AGE     STATUS   CAPABILITIES   READY
secretstore.external-secrets.io/vault   6m48s   Valid    ReadWrite      True

NAME                                                STORETYPE     STORE   REFRESH INTERVAL   STATUS         READY   LAST SYNC
externalsecret.external-secrets.io/student-api-db   SecretStore   vault   1h                 SecretSynced   True    6m46s

NAME                                          AGE     INSTANCES   READY   STATUS                     PRIMARY
cluster.postgresql.cnpg.io/postgres-cluster   6m39s   1           1       Cluster in healthy state   postgres-cluster-1
```

| Component | Release (chart) | Node | Label |
|---|---|---|---|
| API (2 replicas) | `student-api` (own chart, `helm/student-api`) | `student-api` | `type=application` |
| Postgres 18 | `postgres` (`cnpg/cluster` 0.9.0) | `student-api-m02` | `type=database` |
| CloudNativePG operator | `cnpg` (`cnpg/cloudnative-pg` 0.30.0) | `student-api-m03` | `type=dependent_services` |
| Vault 2.2.2 | `vault` (`hashicorp/vault` 0.35.0) | `student-api-m03` | `type=dependent_services` |
| External Secrets | `external-secrets` (`external-secrets` 2.15.0) | `student-api-m03` | `type=dependent_services` |

The chart archives are vendored in `helm/vendor/`; `make helm-verify` checks them against `SHA256SUMS` before every deploy:

```text
$ make helm-verify
cd helm/vendor && shasum -a 256 -c SHA256SUMS
cloudnative-pg-0.30.0.tgz: OK
cluster-0.9.0.tgz: OK
external-secrets-2.15.0.tgz: OK
vault-0.35.0.tgz: OK
```

## One Secret, two consumers

ESO renders Secret `student-api-db` as type `kubernetes.io/basic-auth` with `username`/`password` (what CloudNativePG's `initdb` requires) and `POSTGRES_USER`/`POSTGRES_PASSWORD`/`POSTGRES_DB` (what the API reads). Values redacted:

```text
$ kubectl -n student-api get secret student-api-db -o jsonpath='{.type} {.data}'   # values redacted
kubernetes.io/basic-auth  keys: POSTGRES_DB, POSTGRES_PASSWORD, POSTGRES_USER, password, username
```
