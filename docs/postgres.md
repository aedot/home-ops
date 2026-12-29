# Postgres notes

Each app has its own CNPG cluster in its namespace, from the [cnpg component](../kubernetes/components/cnpg): `<app>-postgres`. The older [postgres component](../kubernetes/components/postgres/README.md) names its clusters `<app>-db`; no app uses it.
Each app has its own CNPG cluster in its namespace, from the [cnpg component](../kubernetes/components/cnpg): `<app>-postgres`.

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

## Backups

Each cluster archives WAL continuously and takes a daily base backup to RustFS on the NAS (`s3://cloudnative-pg/<app>/`), with 30 day retention. The `cnpg-backup-mirror` CronJob in `cnpg-system` copies that bucket to `s3://cnpg-6u9f/nas-mirror/` in Cloudflare R2 every hour, so the off-site copy can be up to an hour behind.

The mirror follows the NAS, including deletions. It changes nothing and fails if the NAS bucket is empty, or if it would delete more than a fifth of the source object count (at least 500), as after a lost or rebuilt NAS. After deleting a large part of the bucket on purpose, delete the same objects from the mirror.

- Run the mirror now
  ```
  kubectl create job -n cnpg-system --from=cronjob/cnpg-backup-mirror cnpg-backup-mirror-manual
  ```

## Restore from the R2 mirror

The mirror has the same layout as the NAS bucket. With an rclone remote for each side (R2 keys are in the Bitwarden item `cloudflare`, RustFS keys in `unraid-s3`), copy it back into the rebuilt bucket:

```
rclone copy --ignore-existing <r2>:cnpg-6u9f/nas-mirror <rustfs>:cloudnative-pg
```

Clusters that are being rebuilt then recover from the NAS as usual. If the clusters survived and only the NAS was lost, the same copy lets the mirror resume; take a new base backup of each cluster afterwards.
