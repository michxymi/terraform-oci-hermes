# ADR-0008: Opt-In Cloudflare Tunnel for Hermes Webapp and Mobile

Status: accepted

## Context and Decision

Hermes Agent provides an official Hermes Mobile app and browser Webapp workspace on port `9120`. Agent Users who want mobile access without installing a VPN client on their phones can reach a private Hermes Host over an outbound-only Cloudflare Tunnel rather than exposing a public IP or inbound OCI port.

The module therefore adds an opt-in (`enable_cloudflare_tunnel`, default `false`) Cloudflare Tunnel capability while remaining strictly OCI-only. The Module Consumer creates and manages the Cloudflare Tunnel, DNS CNAME record, ingress rules, WAF/rate-limiting rules, and Cloudflare Access policies in their own repository or the Cloudflare Dashboard.

When `enable_cloudflare_tunnel` is `true`:

- The Hermes container publishes the Hermes Webapp port (`9120`) strictly on host loopback (`127.0.0.1:9120:9120`) with zero `firewalld`, private subnet Security List, Hermes Host NSG, or OCI Bastion ingress changes.
- The Hermes Host NSG permits TCP and UDP port `7844` egress only to `cloudflare_tunnel_edge_cidr_blocks` (defaulting to Cloudflare's documented IPv4 Anycast tunnel edge ranges `198.41.192.0/24` and `198.41.200.0/24`), reusing the existing TCP `443` egress for Cloudflare management traffic.
- The Hermes Host provisions a dedicated unprivileged `cloudflared` Linux user with a non-overlapping subordinate UID/GID range and runs a hardened pin-backed rootless Podman Quadlet container connecting outbound to Cloudflare's edge and forwarding tunneled HTTPS traffic to `127.0.0.1:9120`.
- The Tunnel Token stays out of band in OCI Vault. A dedicated sync helper fetches only the Tunnel Token into `cloudflared`'s own `tmpfs` directory, while an opt-in Hermes Vault sync wrapper (`/usr/local/libexec/hermes/vault-sync-filtered.sh`) explicitly excludes it from the Hermes container environment before delegating to the canonical `/usr/local/libexec/hermes/vault-sync.sh` even when using a dedicated Vault with no Agent Secret allowlist.
- Plan-time validations require an explicitly tagged or `@sha256`-pinned `cloudflared_image` (rejecting empty, untagged, and `:latest` references), validate `cloudflare_tunnel_token_secret_name` as a trimmed POSIX/Vault identifier, reject overlap between that name and `vault_secret_names`, cap `vault_secret_names` at 48 distinct entries (49 when disabled) to remain within OCI's 50-statement IAM policy limit, validate `cloudflare_tunnel_edge_cidr_blocks` as a non-empty list of IPv4 CIDRs, and expose the active secret name via the `cloudflare_tunnel_token_secret_name` output (`null` when disabled).

When `enable_cloudflare_tunnel` is `false`, all rendered `cloud-init`, Hermes container Quadlet unit, NSG rules, and Vault IAM output remain byte-for-byte identical to the existing release so upgrading Module Consumers see zero drift and no Hermes Host replacement.

## Reconciliation with Existing ADRs

### ADR-0001: Reusable Terraform Module Architecture

The root module stays free of provider credentials, backend blocks, and Cloudflare provider dependencies. Cloudflare control-plane resources live in the Module Consumer's own configuration or Cloudflare Dashboard, so this module remains a reusable OCI-only module pinned by semantic version without adding a second provider authentication, state, or lifecycle surface.

### ADR-0002: Private Network with Free OCI Gateways and Bastion-Only Access

The default remains zero public IP addresses and zero inbound OCI ports with OCI Bastion as the sole administrative path. Cloudflare Tunnel is an explicit opt-in outbound-only path through the NAT Gateway: `cloudflared` initiates QUIC (UDP `7844`) with HTTP/2 (TCP `7844`) fallback strictly to Cloudflare's documented IPv4 edge CIDRs alongside existing HTTPS `443` egress, while port `9120` binds only to host loopback and is never opened in `firewalld`, the Security List, the NSG, or OCI Bastion. Unlike the rejected Tailscale mesh option, the host is not joined to a personal tailnet; instead the Module Consumer exposes a public HTTPS hostname on Cloudflare's edge and must protect it with Hermes Webapp authentication plus Cloudflare WAF/rate-limiting rules.

### ADR-0003: Out-of-Band Agent Secrets via Standard OCI Vault, Instance Principal, and tmpfs

A Tunnel Token is a distinct credential type from an Agent Secret: it is consumed solely by the host-side `cloudflared` daemon and is never accepted as a Terraform variable or written to Terraform state, instance metadata, or disk. It lives out of band in the same OCI Vault (managed or consumer-supplied shared Vault) and is fetched by a dedicated pre-start helper into `cloudflared`'s own `0600` `tmpfs` file, then removed on service stop. When Cloudflare Tunnel is enabled, `hermes.container` invokes a dedicated wrapper (`/usr/local/libexec/hermes/vault-sync-filtered.sh`) that excludes the configured Tunnel Token secret name before delegating to `/usr/local/libexec/hermes/vault-sync.sh` (keeping `vault-sync.sh` and disabled `cloud-init` byte-for-byte unchanged) and before evaluating Day-0 standby; with an explicit Agent Secret allowlist, the Vault IAM policy adds one targeted `read secret-bundles` statement for the Tunnel Token within the 50-statement limit. Rotation updates the secret in OCI Vault and restarts `cloudflared.service` via OCI Bastion without re-applying Terraform or restarting Hermes.

Because OCI Instance Principal identity is scoped to the compute instance rather than individual Linux UIDs, this isolation prevents accidental environment, filesystem, and log exposure rather than creating a separate OCI IAM identity per container. The Module Consumer should treat the Hermes Host as a single OCI trust boundary.

### ADR-0005: Rootless s6-overlay PID 1 User Namespace and Minimal Capabilities

`cloudflared` runs as its own unprivileged Linux user with a subordinate UID/GID range separate from `hermes`'s range, in a rootless Podman Quadlet with a read-only root filesystem, bounded `noexec,nosuid` ephemeral `tmpfs` mounts for `/tmp` and `/var/run`, all capabilities dropped (`DropCapability=ALL`), `NoNewPrivileges=true`, bounded memory and PIDs limits sized for the smallest allowed 1 GB Hermes Host, zero Data Volume mounts, host networking, and `tunnel --no-autoupdate --edge-ip-version 4 run`. The Hermes container hardening from ADR-0005 is unchanged; enabling the tunnel only adds the loopback-only `127.0.0.1:9120:9120` publish. Toggling `enable_cloudflare_tunnel` or bumping `cloudflared_image` changes `cloud-init` metadata and declaratively replaces the Hermes Host while preserving the decoupled Data Volume and OCI Vault secrets, identical to `hermes_image` upgrades.

## Considered Options

- **Opt-in loopback Webapp publish + hardened rootless `cloudflared` Quadlet + scoped port-7844 NSG egress + out-of-band Vault Tunnel Token (chosen):** Preserves the zero-drift default, keeps zero public IPs and zero inbound OCI ports, isolates the Tunnel Token from the prompt-injectable Hermes container, keeps Cloudflare control-plane resources in the consumer's repository, and follows the existing rootless Quadlet and Vault `tmpfs` patterns.
- **Native `cloudflared` RPM installed via `cloud-init` (rejected):** Installs a host-global daemon outside the container hardening posture, loses the pinned container image contract and read-only/bounded-resource controls, and drifts with OS package updates instead of the consumer-pinned `cloudflared_image`.
- **`cloudflared` sidecar container under the existing `hermes` Linux user (rejected):** Shares the `hermes` user, subordinate ID range, and filesystem access to `/opt/data`, widening the blast radius of a compromised tunnel daemon and conflicting with ADR-0005's `keep-id` subuid consumption.
- **Terraform-managed Cloudflare provider resources (rejected):** Violates ADR-0001 by adding a non-OCI provider credential and control-plane lifecycle to the module, coupling module releases to Cloudflare API changes and expanding the trust and secret surface.
- **Generic `cloud-init` hook accepting a Tunnel Token or arbitrary `cloudflared` configuration/command (rejected):** Risks secret values in Terraform state or instance metadata and allows unvalidated, unpinned daemon configurations that bypass the hardened contract; a dedicated validated interface and helper preserves the secret and hardening boundaries.
- **`0.0.0.0/0` egress on port `7844` (rejected):** Opens the tunnel transport port to the entire internet even though `cloudflared` only needs Cloudflare's documented IPv4 Anycast edge ranges; a validated configurable CIDR list retains adaptability if Cloudflare expands its edge ranges without a broad default.

## Consequences

- Existing Module Consumers upgrading with `enable_cloudflare_tunnel = false` see no Terraform diff and no Hermes Host replacement; rendered `cloud-init`, Hermes Quadlet unit, NSG rules, and Vault IAM remain byte-for-byte unchanged.
- Enabling the tunnel intentionally changes `cloud-init` instance metadata and declaratively replaces the Hermes Host while preserving the Data Volume and OCI Vault secrets; on reboot `cloudflared.service` fetches the existing Tunnel Token and reconnects automatically.
- Module Consumers must populate the Tunnel Token out of band in OCI Vault and pin an ARM64-compatible `cloudflared_image`; when the token is absent, `cloudflared` enters a clean Day-0 standby without crash-looping.
- Module Consumers manage Cloudflare Tunnel creation, origin ingress targeting `http://127.0.0.1:9120`, DNS CNAME, WAF/rate-limiting rules, and Hermes application-level Webapp settings (`webapp.enabled`, `webapp.host`, `webapp.port`, `webapp.public_url`, and the mobile connector plugin) outside this module.
- Cloudflare Tunnel is an explicit opt-in exception to the zero-public-exposure default; Module Consumers must configure Hermes Webapp authentication and Cloudflare edge protections appropriate for an internet-reachable endpoint.
