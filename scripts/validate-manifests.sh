#!/usr/bin/env bash
# Builds every Flux Kustomization path under kubernetes/apps and validates the
# rendered output against the CRD schemas. Secrets are skipped because SOPS
# files carry a top-level `sops` key that the Secret schema rejects.
set -Eeuo pipefail

cd "$(git rev-parse --show-toplevel)"

schema_location='https://k8s-schemas.home-operations.com/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
# Keep downloaded schemas between runs to avoid refetching them for every path.
cache="${XDG_CACHE_HOME:-$HOME/.cache}/kubeconform"
mkdir -p "$cache"
status=0
checked=0

mapfile -t paths < <(
    yq -r 'select(.kind == "Kustomization" and .apiVersion == "kustomize.toolkit.fluxcd.io/v1") | .spec.path' \
        kubernetes/apps/*/*/ks.yaml | grep '^\./' | sort -u
)

# Namespace-level kustomizations (components, namespace, Flux Kustomizations)
for ns_dir in kubernetes/apps/*/; do
    [[ -f "${ns_dir}kustomization.yaml" ]] && paths+=("./${ns_dir%/}")
done

for path in "${paths[@]}"; do
    # Flux generates a kustomization.yaml for directories that lack one.
    if [[ ! -f "${path}/kustomization.yaml" ]]; then
        echo "skip (no kustomization.yaml): ${path}"
        continue
    fi

    checked=$((checked + 1))

    if ! rendered=$(kustomize build "${path}" 2>&1); then
        echo "BUILD FAILED: ${path}"
        echo "${rendered}" | head -10
        status=1
        continue
    fi

    # Flux substitutes ${SECRET_DOMAIN} at apply time; use a valid hostname here.
    # CRD schemas are tried first so custom resources don't hit GitHub.
    # shellcheck disable=SC2016
    if ! result=$(echo "${rendered}" \
        | sed 's/\${SECRET_DOMAIN}/example.com/g' \
        | kubeconform -strict -skip Secret -summary -n 2 -cache "$cache" \
            -schema-location "${schema_location}" -schema-location default 2>&1); then
        echo "SCHEMA FAILED: ${path}"
        echo "${result}" | head -10
        status=1
    fi
done

echo "Checked ${checked} paths"
exit "${status}"
