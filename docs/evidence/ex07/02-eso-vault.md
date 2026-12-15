# Ex 7 / 02: ExternalSecret Ready via Vault Kubernetes auth

**Proves:** DB credentials live in Vault (in-cluster, standalone, file storage) and reach the cluster only through ESO, which authenticates to Vault with **Kubernetes auth** (a short-lived service-account token, audience `vault`), not a static token. The Vault role is bound to one service account in one namespace and can only read `secret/student-api/*`. Vault survives a pod restart: it comes back sealed, `make vault-unseal` restores it, and the data is still there.

Captured 2026-12-15 by Claude (run on Akhil's machine at his request) on branch `feat/ex07-k8s-manifests`, cluster from Ex 6 (`make cluster-up`), stack from `make k8s-deploy`. Commands run as `kubectl --context student-api` with the project kubeconfig. Secret values are never printed; only key names and the password length.

## ESO and the synced Secret
```text
$ kubectl -n student-api get secretstore,externalsecret
NAME                                    AGE   STATUS   CAPABILITIES   READY
secretstore.external-secrets.io/vault   12m   Valid    ReadWrite      True

NAME                                                STORETYPE     STORE   REFRESH INTERVAL   STATUS         READY   LAST SYNC
externalsecret.external-secrets.io/student-api-db   SecretStore   vault   1h                 SecretSynced   True    21s

$ kubectl -n student-api get secret student-api-db -o json | jq <keys, owner; values not shown>
{"keys":["POSTGRES_DB","POSTGRES_PASSWORD","POSTGRES_USER"],"ownedBy":"ExternalSecret/student-api-db","passwordLength":31}

# Vault side (scripts/vault.sh configure):
$ vault read -format=json auth/kubernetes/role/student-api | jq .data
{"bound_service_account_names":["student-api-secrets"],"bound_service_account_namespaces":["student-api"],"audience":"vault","token_policies":["student-api-read"],"token_ttl":3600}
$ vault policy read student-api-read
path "secret/data/student-api/*" {
  capabilities = ["read"]
}

# No static Vault token anywhere in the cluster or the repo:
$ kubectl get secrets -A -o json | jq <secrets with a vault token key>
matches: 0
$ git grep -niE "hvs\.|vault_token|root_token" -- k8s/
(none)
```

## Vault restart: sealed, unsealed, data intact, ESO re-syncs
```text
$ kubectl -n vault delete pod vault-0
pod "vault-0" deleted from vault namespace

$ kubectl -n vault get pod vault-0   # back, but sealed: not Ready
NAME      READY   STATUS    RESTARTS   AGE
vault-0   0/1     Running   0          16s
$ scripts/vault.sh status
{
  "initialized": true,
  "sealed": true,
  "version": "2.2.2",
  "storage_type": "file"
}

$ make vault-unseal
==> unseal
{"sealed":false,"progress":0}
$ kubectl -n vault get pod vault-0
NAME      READY   STATUS    RESTARTS   AGE
vault-0   1/1     Running   0          19s
$ scripts/vault.sh seed   # data survived the restart
==> seed: secret/student-api/db exists, leaving it (no rotation)

$ kubectl -n student-api annotate externalsecret student-api-db force-sync=<now> --overwrite; kubectl -n student-api get secretstore,externalsecret
NAME                                    AGE   STATUS   CAPABILITIES   READY
secretstore.external-secrets.io/vault   12m   Valid    ReadWrite      True

NAME                                                STORETYPE     STORE   REFRESH INTERVAL   STATUS         READY   LAST SYNC
externalsecret.external-secrets.io/student-api-db   SecretStore   vault   1h                 SecretSynced   True    4s
```

**Bug found by this test (fixed before capture):** the first version of the `fix-data-perms` init container ran `chown -R`. It worked on an empty volume, but on restart it failed with `chown: /vault/data/core: Permission denied` (a root container with only CHOWN/FOWNER can't read into Vault's 0700 subdirectories), leaving Vault in `Init:CrashLoopBackOff`. Postgres had the same init container. Both now chown the top-level directory only, and only when its owner is wrong.
