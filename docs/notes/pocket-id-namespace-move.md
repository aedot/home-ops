# pocket-id: move to `identity-system` and `id.${SECRET_DOMAIN}`

**Do steps 1-7 before the change reaches `main`.** Flux applies it as soon as it lands, and without these steps:

- Deleting the old `PocketIDUserGroup` objects deletes the groups, and their memberships, inside Pocket ID.
- The old operator's `ClusterRole` and bindings block the new install.
- The old and new database clusters archive WAL to the same path.
- Kopiur rejects the new `SnapshotPolicy` while the old one holds the same identity.

Pocket ID is down from step 2 until step 8 finishes. Passkeys are bound to the hostname, so **every passkey stops working** on `id.` (step 10).

The commands are for `fish`.

## Before the push

1. Stop Flux reverting the steps below. A suspended Kustomization is also removed without pruning, so the old PVC and database stay.

   ```fish
   for ks in pocket-id-operator pocket-id pocket-id-database
       flux suspend kustomization $ks -n security
   end
   ```

2. Stop the operator, then Pocket ID.

   ```fish
   kubectl scale deploy/pocket-id-operator -n security --replicas=0
   kubectl rollout status deploy/pocket-id-operator -n security
   kubectl scale deploy/pocketid -n security --replicas=0
   kubectl wait -n security --for=delete pod -l app.kubernetes.io/name=pocket-id --timeout=2m
   ```

3. Take a final database backup and volume snapshot. The new namespace restores from these, so both waits must succeed.

   ```fish
   echo '{"apiVersion":"postgresql.cnpg.io/v1","kind":"Backup","metadata":{"name":"pocket-id-cutover","namespace":"security"},"spec":{"cluster":{"name":"pocket-id-postgres"},"method":"plugin","pluginConfiguration":{"name":"barman-cloud.cloudnative-pg.io"}}}' | kubectl create -f -
   echo '{"apiVersion":"kopiur.home-operations.com/v1alpha1","kind":"Snapshot","metadata":{"name":"pocket-id-cutover","namespace":"security"},"spec":{"policyRef":{"name":"pocket-id"},"deletionPolicy":"Retain"}}' | kubectl create -f -
   kubectl wait -n security backup.postgresql.cnpg.io/pocket-id-cutover --for=jsonpath='{.status.phase}'=completed --timeout=10m
   kubectl wait -n security snapshots.kopiur.home-operations.com/pocket-id-cutover --for=jsonpath='{.status.phase}'=Succeeded --timeout=10m
   ```

4. Hibernate the old database. Its pods stop and its PVCs stay.

   ```fish
   kubectl annotate cluster.postgresql.cnpg.io pocket-id-postgres -n security cnpg.io/hibernation=on
   kubectl wait -n security --for=delete pod -l cnpg.io/cluster=pocket-id-postgres --timeout=5m
   ```

5. Remove the old snapshot schedule and policy. The snapshots stay in the repository.

   ```fish
   kubectl delete snapshotschedules.kopiur.home-operations.com pocket-id -n security
   kubectl delete snapshotpolicies.kopiur.home-operations.com pocket-id -n security
   ```

6. Remove the old groups and instance. Clearing the finalizers first keeps the groups in Pocket ID; the new groups adopt them by name.

   ```fish
   for g in sso-admin sso-dev sso-family sso-guests sso-users
       kubectl patch pocketidusergroup $g -n security --type=merge -p '{"metadata":{"finalizers":null}}'
       kubectl delete pocketidusergroup $g -n security
   end
   kubectl delete pocketidinstance pocketid -n security
   ```

7. Uninstall the old operator. Its CRDs stay, so the `PocketIDOIDCClient` objects are untouched.

   ```fish
   kubectl delete helmrelease pocket-id-operator -n security
   kubectl get clusterrole pocket-id-operator-manager-role # expect NotFound
   ```

## Push

8. Merge or push, then reconcile.

   ```fish
   just kube reconcile
   flux get kustomizations -n identity-system
   ```

## After

9. Check that the data came back.

   ```fish
   kubectl get cluster.postgresql.cnpg.io,pvc -n identity-system
   kubectl get restores.kopiur.home-operations.com pocket-id -n identity-system -o yaml
   kubectl get pocketidinstance,pocketidusergroup -n identity-system
   kubectl get pocketidoidcclient -A
   ```

10. Sign in with a one-time link and register a new passkey. Repeat for each user, or send them login links from the admin UI.

    ```fish
    kubectl exec -n identity-system deploy/pocketid -- /app/pocket-id one-time-access-token <username>
    ```

    Also update anything outside this repository that points at `sso.${SECRET_DOMAIN}`.

11. Once you are satisfied, delete the old namespace. This removes the old PVC and database volumes for good.

    ```fish
    kubectl delete namespace security
    ```
