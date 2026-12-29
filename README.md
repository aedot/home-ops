<div align="center">

  ### My Home Operations Repository <img src="https://fonts.gstatic.com/s/e/notoemoji/latest/1f680/512.gif" alt="🚀" width="16" height="16">

_... managed with [Flux](https://github.com/fluxcd/flux2), [Renovate](https://github.com/renovatebot/renovate), and [GitHub Actions](https://github.com/features/actions)_ <img src="https://fonts.gstatic.com/s/e/notoemoji/latest/1f916/512.gif" alt="🤖" width="16" height="16">

</div>

---

## <img src="https://fonts.gstatic.com/s/e/notoemoji/latest/1f4a1/512.gif" alt="💡" width="20" height="20"> Overview

This is a repository for my home infrastructure and Kubernetes cluster. I try to adhere to Infrastructure as Code (IaC) and GitOps practices using tools like [Kubernetes](https://github.com/kubernetes/kubernetes), [Flux](https://github.com/fluxcd/flux2), [Renovate](https://github.com/renovatebot/renovate), and [GitHub Actions](https://github.com/features/actions).

---

## <img src="https://fonts.gstatic.com/s/e/notoemoji/latest/1f331/512.gif" alt="🌱" width="20" height="20"> Kubernetes

This semi hyper-converged cluster runs on three [Talos Linux](https://github.com/siderolabs/talos) control-plane nodes that also run workloads. Talos is an immutable and ephemeral Linux distribution tailored for [Kubernetes](https://github.com/kubernetes/kubernetes). [Longhorn](https://github.com/longhorn/longhorn) (v2 data engine only) supplies my workloads with persistent block storage.

There is a template at [onedr0p/cluster-template](https://github.com/onedr0p/cluster-template) if you want to follow along with some of the practices I use here.

For how the pieces fit together see [ARCHITECTURE.md](./ARCHITECTURE.md); for day-to-day commands and conventions see [AGENTS.md](./AGENTS.md) and [docs/CONTRIBUTING.md](./docs/CONTRIBUTING.md).

### Core Components

- [actions-runner-controller](https://github.com/actions/actions-runner-controller): Self-hosted GitHub runners.
- [cert-manager](https://github.com/cert-manager/cert-manager): Creates SSL certificates for services in my cluster.
- [cilium](https://github.com/cilium/cilium): eBPF-based networking for my workloads.
- [cloudflared](https://github.com/cloudflare/cloudflared): Enables Cloudflare secure access to my routes.
- [cloudnative-pg](https://github.com/cloudnative-pg/cloudnative-pg): Per-app PostgreSQL clusters with backups to the NAS, mirrored to Cloudflare R2.
- [dragonfly](https://github.com/dragonflydb/dragonfly): Redis-compatible in-memory datastore.
- [envoy-gateway](https://github.com/envoyproxy/gateway): Gateway API management for my HTTPRoutes.
- [external-dns](https://github.com/kubernetes-sigs/external-dns): Automatically syncs ingress DNS records to a DNS provider.
- [external-secrets](https://github.com/external-secrets/external-secrets): Managed Kubernetes secrets using [bitwarden-sdk](https://github.com/bitwarden/sdk-sm).
- [flux-operator](https://github.com/controlplaneio-fluxcd/flux-operator): Manages the Flux installation.
- [kopiur](https://github.com/home-operations/kopiur): Backup and recovery of persistent volume claims.
- [longhorn](https://github.com/longhorn/longhorn): Distributed block storage for persistent storage.
- [multus](https://github.com/k8snetworkplumbingwg/multus-cni): Multi-homed pod networking.
- [spegel](https://github.com/spegel-org/spegel): Stateless cluster local OCI registry mirror.
- [tuppr](https://github.com/home-operations/tuppr): Rolling Talos and Kubernetes upgrades.
- [victoria-metrics](https://github.com/VictoriaMetrics/VictoriaMetrics): Metrics and logs, alongside Grafana and Gatus.

### GitOps

[Flux](https://github.com/fluxcd/flux2) watches my [kubernetes](./kubernetes) folder and makes the changes to my clusters based on the state of my Git repository.

The way Flux works for me here is it will recursively search the [kubernetes/apps](./kubernetes/apps) folder until it finds the most top level `kustomization.yaml` per directory and then apply all the resources listed in it. That aforementioned `kustomization.yaml` will generally only have a namespace resource and one or many Flux kustomizations (`ks.yaml`). Under the control of those Flux kustomizations there will be a `HelmRelease` or other resources related to the application which will be applied.

[Renovate](https://github.com/renovatebot/renovate) monitors my **entire** repository for dependency updates, automatically creating a PR when updates are found. When some PRs are merged Flux applies the changes to my cluster.

### Directories

This Git repository contains the following top-level directories.

```sh
📁 bootstrap       # Helmfile and recipes that bring up a fresh cluster
📁 docs            # Contributing guide, runbooks and migration notes
📁 kubernetes      # Kubernetes cluster defined as code
├─📁 apps          # Apps deployed into my cluster grouped by namespace
├─📁 components    # Re-usable kustomize components
└─📁 flux          # Flux system configuration
📁 scripts         # Manifest validation and SOPS helpers
📁 talos           # Talos machine configuration templates
```

---

## <img src="https://fonts.gstatic.com/s/e/notoemoji/latest/1f30e/512.gif" alt="🌎" width="20" height="20"> DNS

In my cluster there are two instances of [ExternalDNS](https://github.com/kubernetes-sigs/external-dns) running. One for syncing private DNS records to my `UDM SE` using [ExternalDNS webhook provider for UniFi](https://github.com/kashalls/external-dns-unifi-webhook), while another instance syncs public DNS to `Cloudflare`. This setup is managed by creating routes with two specific gateways: `internal` for private DNS and `external` for public DNS. The `external-dns` instances then sync the DNS records to their respective platforms accordingly.

---
