# Postgres notes

Each app has its own CNPG cluster in its namespace, from the [cnpg component](../kubernetes/components/cnpg): `<app>-postgres`. The older [postgres component](../kubernetes/components/postgres/README.md) names its clusters `<app>-db` and is still attached to tracearr.

## Per-app clusters

- Trigger a manual S3 base backup
  ```
  kubectl annotate cluster <app>-postgres -n <namespace> postgresql.cnpg.io/backup=true --overwrite
  ```
- Open a psql shell on the primary
  ```
  kubectl exec -it -n <namespace> <app>-postgres-1 -c postgres -- psql -U postgres -d <app>
  ```
- List tables
  ```
  \dt
  ```
