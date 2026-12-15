# Ex 9 / 01: Argo CD deploys the whole stack from Git, on a fresh cluster

**Proves:** from an empty cluster, `make cluster-up` + `make argocd-bootstrap` gives six Applications, all Synced and Healthy, with every pod on its labelled node. Applications, the AppProject and the repository Secret come from manifests in Git. Auto-sync with prune and self-heal is on, and manual drift is reverted.

Captured 2026-12-16 by Claude (run on Akhil's machine at his request) on branch `feat/ex09-argocd`. The Ex 8 cluster was deleted first (`make cluster-delete && make cluster-up`), so this is also the first from-scratch run of the Helm charts (the gap noted in ADR-0006): new Vault, new keys, new DB password. Argo CD tracked the branch (`make argocd-bootstrap ARGOCD_REVISION=feat/ex09-argocd`). The Applications point at the same commit, `fbea39e`.

Text output instead of a UI screenshot: it shows the same sync/health state and is searchable.

## Applications and pods

```text
$ make argocd-status
APP                WAVE     SYNC     HEALTH    REVISION
cnpg               1        Synced   Healthy   fbea39eb6b5a601d4aa2d8e671043bb1ebe1cec8
external-secrets   1        Synced   Healthy   fbea39eb6b5a601d4aa2d8e671043bb1ebe1cec8
postgres           2        Synced   Healthy   fbea39eb6b5a601d4aa2d8e671043bb1ebe1cec8
root               <none>   Synced   Healthy   fbea39eb6b5a601d4aa2d8e671043bb1ebe1cec8
student-api        2        Synced   Healthy   fbea39eb6b5a601d4aa2d8e671043bb1ebe1cec8
vault              0        Synced   Healthy   fbea39eb6b5a601d4aa2d8e671043bb1ebe1cec8
NAMESPACE            NAME                                                READY   STATUS    RESTARTS   AGE     IP              NODE              NOMINATED NODE   READINESS GATES
argocd               argocd-application-controller-0                     1/1     Running   0          6m57s   10.244.135.70   student-api-m03   <none>           <none>
argocd               argocd-redis-64d6765d67-dcstn                       1/1     Running   0          6m57s   10.244.135.67   student-api-m03   <none>           <none>
argocd               argocd-repo-server-58d9d666dc-6cgmw                 1/1     Running   0          6m57s   10.244.135.68   student-api-m03   <none>           <none>
argocd               argocd-server-6f79cbf76b-vgr7z                      1/1     Running   0          6m57s   10.244.135.69   student-api-m03   <none>           <none>
cnpg-system          cnpg-cloudnative-pg-b7d9df6b9-hw8xd                 1/1     Running   0          5m49s   10.244.135.73   student-api-m03   <none>           <none>
external-secrets     external-secrets-5b88fb97d8-lk644                   1/1     Running   0          5m48s   10.244.135.75   student-api-m03   <none>           <none>
external-secrets     external-secrets-cert-controller-64988b5448-vtrtd   1/1     Running   0          5m48s   10.244.135.76   student-api-m03   <none>           <none>
external-secrets     external-secrets-webhook-5d5d4887cd-47k7t           1/1     Running   0          5m48s   10.244.135.74   student-api-m03   <none>           <none>
student-api          postgres-cluster-1                                  1/1     Running   0          3m15s   10.244.46.130   student-api-m02   <none>           <none>
student-api          student-api-cc5cbb785-dq9dh                         1/1     Running   0          3m15s   10.244.64.132   student-api       <none>           <none>
student-api          student-api-cc5cbb785-vqn6f                         1/1     Running   0          67s     10.244.64.133   student-api       <none>           <none>
vault                vault-0                                             1/1     Running   0          6m32s   10.244.135.72   student-api-m03   <none>           <none>
```

The waves ran in order. Wave 0 (`vault`) stayed Progressing until the bootstrap's `vault-setup` step initialised and unsealed Vault. Then wave 1 (ESO, the CNPG operator) went Healthy, then wave 2 (the API and Postgres). From the bootstrap log:

```text
pod/vault-0 condition met
==> init: 1 key share / threshold 1 -> .vault/init.json
==> unseal
==> seed: generating DB credentials at secret/student-api/db
```

The first bootstrap run stopped one step early: `root` reported Healthy in the moment before it had created its children, so `make` moved on before the `student-api` namespace existed. The target now waits for all five child apps to exist and then for every app to be Healthy. The stack itself converged on its own (all Healthy about 2 minutes later), and Postman passed against it (9/9).

## Declared in Git, not clicked

```text
$ kubectl -n argocd get secret -l argocd.argoproj.io/secret-type=repository     # argocd/bootstrap/repository.yaml
NAME                               TYPE     DATA   AGE
secret/repo-student-api-platform   Opaque   3      6m39s
student-api   6m39s
$ kubectl -n argocd get applications -o custom-columns=APP:...,AUTO-SYNC:...,PATH:...  # argocd/bootstrap/root.yaml -> argocd/apps
APP                AUTO-SYNC                       PATH
cnpg               map[prune:true selfHeal:true]   helm/vendor/cloudnative-pg-0.30.0
external-secrets   map[prune:true selfHeal:true]   helm/vendor/external-secrets-2.15.0
postgres           map[prune:true selfHeal:true]   helm/vendor/cluster-0.9.0
root               map[prune:true selfHeal:true]   argocd/apps
student-api        map[prune:true selfHeal:true]   helm/student-api
vault              map[prune:true selfHeal:true]   helm/vendor/vault-0.35.0
```

## Self-heal

Scaling the API by hand is drift. Argo CD put `spec.replicas` back to 2 within 3 seconds, with an automated sync:

```text
18:54:24
deployment.apps/student-api scaled
18:54:27 spec.replicas back to 2
{"automated":true}  successfully synced (all tasks run)
```
