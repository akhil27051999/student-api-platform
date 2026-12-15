# Ex 7 / 01: pods on the expected nodes; init containers ran migrations

**Proves:** app and DB run in the `student-api` namespace, Vault and ESO in their own namespaces; every pod is on the node its `type=` label calls for. Each API pod ran `wait-for-db` then `migrate` as init containers before starting, and runs the pinned image `sha-f9c4f6e`.

Captured 2026-12-15 by Claude (run on Akhil's machine at his request) on branch `feat/ex07-k8s-manifests`, cluster from Ex 6 (`make cluster-up`), stack from `make k8s-deploy`. Commands run as `kubectl --context student-api` with the project kubeconfig.

```text
$ kubectl get nodes -L type
NAME             STATUS  TYPE
student-api      Ready   application
student-api-m02  Ready   database
student-api-m03  Ready   dependent_services

$ kubectl get pods -n student-api -n vault -n external-secrets -o wide   # (3 namespaces, trimmed to name/ready/status/node)
NAMESPACE         NAME                                               READY  STATUS   NODE
external-secrets  external-secrets-5b88fb97d8-9jvz7                  1/1    Running  student-api-m03
external-secrets  external-secrets-cert-controller-64988b5448-bj2xj  1/1    Running  student-api-m03
external-secrets  external-secrets-webhook-5d5d4887cd-gv6qj          1/1    Running  student-api-m03
student-api       postgres-0                                         1/1    Running  student-api-m02
student-api       student-api-789b8db79f-dm55k                       1/1    Running  student-api
student-api       student-api-789b8db79f-hpcf6                       1/1    Running  student-api
vault             vault-0                                            1/1    Running  student-api-m03

# init containers of each API pod (wait-for-db, then migrate) and the pinned image:
student-api-789b8db79f-dm55k: wait-for-db=Completed(exit 0), migrate=Completed(exit 0)  image=ghcr.io/akhil27051999/student-api:sha-f9c4f6e
student-api-789b8db79f-hpcf6: wait-for-db=Completed(exit 0), migrate=Completed(exit 0)  image=ghcr.io/akhil27051999/student-api:sha-f9c4f6e

$ kubectl -n student-api logs student-api-789b8db79f-dm55k -c migrate
INFO  [alembic.runtime.migration] Context impl PostgresqlImpl.
INFO  [alembic.runtime.migration] Will assume transactional DDL.
$ kubectl -n student-api logs student-api-789b8db79f-hpcf6 -c migrate
INFO  [alembic.runtime.migration] Context impl PostgresqlImpl.
INFO  [alembic.runtime.migration] Will assume transactional DDL.
```

The pods above are from a `rollout restart`, so their `migrate` found the schema already at head. The first deploy's migrate log (pod `student-api-f954cc699-xqtql`, same manifests) applied it:
```text
INFO  [alembic.runtime.migration] Context impl PostgresqlImpl.
INFO  [alembic.runtime.migration] Will assume transactional DDL.
INFO  [alembic.runtime.migration] Running upgrade  -> a1db38248460, create students table
```

| Component | Namespace | Required node | Actual node |
|---|---|---|---|
| API (2 replicas) | student-api | `type=application` | `student-api` |
| Postgres | student-api | `type=database` | `student-api-m02` |
| Vault | vault | `type=dependent_services` | `student-api-m03` |
| ESO (controller, webhook, cert-controller) | external-secrets | `type=dependent_services` | `student-api-m03` |
