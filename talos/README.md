# Talos

This directory holds the [Talos Linux](https://www.talos.dev) machine configuration for the cluster.
Patches of several YAML documents build the configuration in layers. Nothing applies this directory
automatically. Recipes render the configuration on demand, and `talosctl` pushes it to the nodes.

## Layout

| Path                          | Purpose                                                      |
| ----------------------------- | ------------------------------------------------------------ |
| `cluster.yaml.j2`             | Documents applied to every node, including the network setup |
| `controlplane.yaml.j2`        | Control-plane-only documents, including `machine.type`       |
| `nodes/<role>/<node>.yaml.j2` | Per-node documents (hostname, NIC alias, install disk)       |
| `schematic.yaml.j2`           | Shared [Image Factory](https://factory.talos.dev) schematic  |
| `talsecret.sops.yaml`         | SOPS-encrypted secrets bundle (`talosctl gen secrets` format) |
| `mod.just`                    | Recipes (`just talos ...`)                                   |

## Rendering

`just talos render-config <node>` builds the final machine configuration in three layers:

```
talosctl machineconfig patch <(cluster.yaml.j2) \
    -p @<(<role>.yaml.j2) \
    -p @<(nodes/<role>/<node>.yaml.j2)
```

Each layer passes through `minijinja-cli --strict` before `talosctl` merges the layers. The recipe
passes the schematic ID and the node name as `-D` defines. `talosctl` merges each later patch into
the earlier layers with a strategic merge. It deep-merges documents that have the same kind and
name, and it appends new documents.

The directory of a node file is the single source of truth for the role of the node. The recipe
chooses the role patch from the `nodes/<role>/` directory that contains the node file. The role
patch sets `machine.type`, and the node file does not.

The node name is the node IP, because the same value is the `talosctl -n` target and the file name.

## Secrets

Templates reference secrets as `sops://<path>` tokens, for example `sops://certs.os.crt`.
`scripts/sops-inject.sh` replaces each token with the value at that path in `talsecret.sops.yaml`.

- `machine.ca` merges as one unit of certificate and key. A patch that supplies only `key` blanks
  `crt`. For this reason, `controlplane.yaml.j2` repeats the `crt` reference next to the key.
- The secrets bundle holds certificates and keys as base64 (the v1alpha1 format), but the CA and
  service account documents take PEM. The YAML `!!binary` tag decodes the base64 when `talosctl`
  parses the patch.

## Schematics

The schematic defines the Image Factory build: the system extensions and the kernel arguments. The
private `schematic-id` recipe sends the schematic to the factory with a POST request. The factory
returns an ID that it derives from the content. The templates put this ID in the installer image of
the `UnattendedInstallConfig` document. `upgrade-node` uses the same ID.

## UPS shutdown

The `siderolabs/nut-client` extension runs `upsmon` against the NUT server on `oduduwa`. The
`nut-client` `ExtensionServiceConfig` in `cluster.yaml.j2` holds the `upsmon.conf`. The user needs
`upsmon secondary` in `upsd.users` on the NUT server. Its credentials are the `nut.user` and
`nut.password` keys in `talsecret.sops.yaml`. Adding the extension changes the schematic, so run
`just talos upgrade-node <node>` before `apply-node`. Verify with `talosctl service ext-nut-client`.

## Gotchas

- Talos 1.14 does not register `EtcdCAConfig` or `EtcdMemberConfig`. The etcd CA and member
  settings stay in the legacy `cluster.etcd` block of `controlplane.yaml.j2` until 1.15.
- Talos 1.14 rejects `hostDNS.logLevel` in `ResolverConfig` and `extraTags` in `KmsgLogConfig`.

## Common tasks

```sh
just talos render-config <node>      # render a node's full machine config to stdout
just talos validate-config <node>    # render and validate it
just talos apply-node <node>         # render and apply (talosctl apply-config)
just talos upgrade-node <node>       # upgrade Talos using the schematic image
just talos upgrade-k8s               # upgrade Kubernetes to the kubelet version in cluster.yaml.j2
```

After a refactor of these templates, make sure that
`just talos render-config <node> | talosctl -n <node> apply-config -f /dev/stdin --dry-run` reports
"No changes." on every node.
