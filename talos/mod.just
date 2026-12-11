set quiet
set shell := ['bash', '-euo', 'pipefail', '-c']
set script-interpreter := ['bash', '-euo', 'pipefail']

[private]
default:
    just talos -l

[confirm('Apply Talos config to ' + node + ' — continue? [y/N]')]
[doc('Apply Talos config to a node')]
[group('talos')]
apply-node node *args:
    just talos render-config {{ node }} | talosctl -n {{ node }} apply-config -f /dev/stdin {{ args }}

[doc('Render the merged Talos machine config for a node')]
[group('talos')]
render-config node:
    #!/usr/bin/env bash
    set -euo pipefail
    NODE_FILE="$(just talos node-file {{ node }})"
    ROLE="$(basename "$(dirname "$NODE_FILE")")"
    SCHEMATIC="$(just talos schematic-id)"
    talosctl machineconfig patch <(just template "{{ source_directory() }}/cluster.yaml.j2" --strict -D "schematic=$SCHEMATIC" -D "node={{ node }}") \
        -p @<(just template "{{ source_directory() }}/$ROLE.yaml.j2" --strict) \
        -p @<(just template "$NODE_FILE" --strict)

[doc('Validate the merged Talos machine config for a node')]
[group('talos')]
validate-config node:
    just talos render-config {{ node }} | talosctl validate -m metal -c /dev/stdin

[confirm('Reboot node ' + node + ' — continue? [y/N]')]
[doc('Reboot a node')]
[group('talos')]
reboot-node node *args:
    talosctl -n {{ node }} reboot {{ args }}

[confirm('Shutdown node ' + node + ' — continue? [y/N]')]
[doc('Shutdown a node')]
[group('talos')]
shutdown-node node *args:
    talosctl -n {{ node }} shutdown --force {{ args }}

[confirm('This resets ' + node + ' to maintenance mode (DESTRUCTIVE) — continue? [y/N]')]
[doc('Reset a single node back to maintenance mode (DESTRUCTIVE)')]
[group('talos')]
reset-node node *args:
    talosctl -n {{ node }} reset \
        --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL \
        --reboot --graceful=false --wait=false {{ args }}

[confirm('This ALSO wipes both NVMe data disks (/dev/nvme0n1 and /dev/nvme1n1) on ' + node + ' — its storage is destroyed. Continue? [y/N]')]
[doc('Reset a single node AND wipe both its NVMe data disks (DESTRUCTIVE)')]
[group('talos')]
reset-node-wipe-data node *args:
    talosctl -n {{ node }} reset \
        --system-labels-to-wipe STATE --system-labels-to-wipe EPHEMERAL \
        --user-disks-to-wipe /dev/nvme0n1 --user-disks-to-wipe /dev/nvme1n1 \
        --reboot --graceful=false --wait=false {{ args }}

[doc('Reset a single node AND wipe ALL its disks, including the system disk (DESTRUCTIVE)')]
[group('talos')]
reset-node-wipe-all node *args:
    #!/usr/bin/env bash
    set -euo pipefail
    SYSDISK="$(talosctl -n {{ node }} get systemdisk -o json | jq -r '.spec.devPath')"
    mapfile -t DISKS < <(talosctl -n {{ node }} get disks -o json \
        | jq -r --arg sys "$SYSDISK" 'select(.spec.transport == "nvme" and .spec.dev_path != $sys) | .spec.dev_path')
    echo "Node:        {{ node }}"
    echo "System disk: $SYSDISK (WHOLE DISK wiped, node will NOT boot afterwards)"
    echo "Data disks:  ${DISKS[*]:-none}"
    read -r -p "This DESTROYS EVERYTHING on {{ node }}. Continue? [y/N] " ans
    [[ "$ans" == [yY] ]] || exit 1
    ARGS=()
    for d in "${DISKS[@]}"; do ARGS+=(--user-disks-to-wipe "$d"); done
    talosctl -n {{ node }} reset \
        --wipe-mode all "${ARGS[@]}" \
        --reboot --graceful=false --wait=false {{ args }}

[confirm('Upgrade Kubernetes on the cluster — continue? [y/N]')]
[doc('Upgrade Kubernetes to the kubelet version in cluster.yaml.j2')]
[group('talos')]
upgrade-k8s:
    talosctl upgrade-k8s --to "$(just template "{{ source_directory() }}/cluster.yaml.j2" | yq -r -e 'select(.kind == "KubeletConfig") | .image | split(":") | .[1]')"

[confirm('Upgrade Talos on ' + node + ' — continue? [y/N]')]
[doc('Upgrade Talos on a single node to the installer image in cluster.yaml.j2')]
[group('talos')]
upgrade-node node *args:
    talosctl -n {{ node }} upgrade -i "$(just talos machine-image {{ node }})" -m powercycle --timeout=10m {{ args }}

[doc('Generate a Talos factory schematic ID from schematic.yaml.j2')]
[group('talos')]
schematic-id:
    curl -sX POST --data-binary @<(just template "{{ source_directory() }}/schematic.yaml.j2") "https://factory.talos.dev/schematics" | jq -r '.id'

[private]
node-file node:
    #!/usr/bin/env bash
    set -euo pipefail
    FILES=("{{ source_directory() }}"/nodes/*/"{{ node }}.yaml.j2")
    [[ ${#FILES[@]} -eq 1 && -f "${FILES[0]}" ]] || { echo "no unique node file for {{ node }} under nodes/<role>/" >&2; exit 1; }
    echo "${FILES[0]}"

[private]
machine-image node:
    SCHEMATIC="$(just talos schematic-id)" && just template "{{ source_directory() }}/cluster.yaml.j2" -D "schematic=$SCHEMATIC" -D "node={{ node }}" | yq -r -e 'select(.kind == "UnattendedInstallConfig") | .installer.image'
