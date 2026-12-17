# terraform-oci-hermes

Reusable HashiCorp Terraform module for provisioning a hardened, Always Free Oracle Cloud Infrastructure (OCI) environment to run the [Hermes Agent](https://github.com/NousResearch/hermes-agent) on a Pay As You Go (PAYG) OCI account.

## Architecture Overview

This module enforces a security-first, $0 Always Free PAYG posture across every layer:

- **Reusable module boundary ([ADR-0001](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0001-reusable-terraform-module-architecture.md)):** The root module declares only Terraform/provider version constraints, variables, resources, and outputs. Module Consumers pin a semantic version constraint and bring their own OCI provider authentication and remote state backend.
- **Private-only networking and Bastion access ([ADR-0002](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0002-private-network-and-bastion-only-access.md)):** The Hermes Host runs on Oracle Linux 9 (ARM64 `VM.Standard.A1.Flex`) inside a private subnet with zero public IP addresses and zero permanent SSH keys by default. Outbound internet traffic flows through a free OCI NAT Gateway, Oracle Services Network traffic (OCI Vault and OS packages) flows privately through a free OCI Service Gateway, a strict Network Security Group (NSG) paired with a tightly scoped subnet Security List (zero ingress, zero internet egress, and intra-subnet TCP `22`/`8642` egress solely for OCI Bastion's private endpoint) restricts egress to HTTPS (`443`), DNS (`53`), and NTP (`123`), and administrative access uses ephemeral OCI Bastion Managed SSH or port-forwarding (`8642`) sessions scoped to an explicit CIDR allowlist.
- **Out-of-band Agent Secrets in `tmpfs` ([ADR-0003](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0003-out-of-band-vault-secrets-via-instance-principal-and-tmpfs.md)):** Terraform provisions an Always Free Standard OCI Vault, a software-protected AES-256 master encryption key, and a least-privilege Instance Principal Dynamic Group and IAM policy, but never accepts or stores Agent Secret values. At service start, a systemd `ExecCondition` helper validates that the Data Volume contains no persisted dotenv credentials, fetches active secrets over the Service Gateway into an in-memory `tmpfs` (`0600`) environment file, synthesizes an ephemeral loopback `API_SERVER_KEY` in `tmpfs` when `API_SERVER_KEY` is not stored in OCI Vault, and overlays `/opt/data/.env` with a read-only 0-byte `tmpfs` mask (`0444`).
- **Decoupled Data Volume and Always Free backups ([ADR-0004](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0004-decoupled-data-volume-and-custom-always-free-backups.md)):** Durable agent state lives on a separate paravirtualized Data Volume mounted at `/opt/data` (formatted only when uninitialized so state survives Hermes Host replacement) and protected by a custom weekly incremental backup policy bounded to stay within OCI's tenancy-wide 5-backup Always Free cap.
- **Hardened rootless container runtime ([ADR-0005](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0005-rootless-s6-overlay-userns-and-minimal-capabilities.md)):** Cloud-init enforces SELinux (`enforcing`), `firewalld` (`DROP` default with subnet-scoped ports `22` and `8642`), `dnf-automatic.timer` security updates, bounded `journald`, and a rootless Podman systemd Quadlet targeting `s6-overlay` PID 1 (`User=0`/`Group=0` inside `UserNS=keep-id:uid=10000,gid=10000` so PID 1 maps to an unprivileged host subordinate UID while supervised Hermes processes drop via `s6-setuidgid` to container UID `10000`, mapped 1:1 to host `hermes`, with zero effective capabilities; `DropCapability=ALL` plus only the six minimal namespace-scoped `s6-overlay` boot capabilities `CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `KILL`, `SETGID`, and `SETUID`; `NoNewPrivileges=true`; plain `:Z` SELinux bind mount without `:U`; bounded memory/PIDs; and zero host container sockets).
- **Drift-free host OS image lifecycle ([ADR-0007](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0007-drift-free-host-image-lifecycle.md)):** By default (`host_image_id = null`), the module resolves the latest standard Oracle Linux 9 ARM64 platform image on creation or intentional replacement while ignoring subsequent upstream Oracle image releases on routine `terraform apply` runs. Module Consumers can also pin an explicit OCI compute image OCID via `host_image_id` for declarative GitOps rollouts (`null` -> `A` -> `B` -> `null`), inspect the active image OCID via `instance_image_id`, and keep `hermes_image` (the Hermes Agent container image) strictly separate from the host OS image.
- **Opt-in Cloudflare Tunnel for Hermes Webapp & Mobile ([ADR-0008](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0008-cloudflare-tunnel.md)):** Disabled by default (`enable_cloudflare_tunnel = false`) with zero Terraform diff for existing deployments. When opted in with a consumer-pinned ARM64 `cloudflared_image`, the Hermes container publishes the Webapp port (`9120`) strictly on host loopback (`127.0.0.1:9120:9120`) with zero public IP addresses and zero inbound OCI ports; a dedicated unprivileged `cloudflared` Linux user runs a hardened rootless Podman Quadlet (`ReadOnly=true`, `DropCapability=ALL`, `NoNewPrivileges=true`, bounded memory/PIDs, zero Data Volume mounts, host networking) connecting outbound on TCP/UDP port `7844` strictly to `cloudflare_tunnel_edge_cidr_blocks`; and the **Tunnel Token** stays out of band in OCI Vault, loaded only into `cloudflared`'s own `0600` `tmpfs` file and explicitly excluded from the Hermes container environment. The module remains strictly OCI-only with zero Cloudflare provider dependency ([ADR-0001](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0001-reusable-terraform-module-architecture.md)).

Domain terms (`Module Consumer`, `Agent User`, `Hermes Host`, `Data Volume`, `Target Compartment`, `Agent Secret`, `Tunnel Token`, `Module Release`) are defined in [GLOSSARY.md](https://github.com/michxymi/terraform-oci-hermes/blob/main/GLOSSARY.md).

## Usage

This module is published on the public Terraform Registry as [`michxymi/hermes/oci`](https://registry.terraform.io/modules/michxymi/hermes/oci) ([ADR-0006](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0006-public-terraform-registry-publishing.md)). Pin it to a semantic version constraint and supply your own OCI `provider` and `backend` blocks:

```hcl
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 6.0.0"
    }
  }
}

provider "oci" {
  region = "us-phoenix-1"
}

module "hermes" {
  source  = "michxymi/hermes/oci"
  version = "~> 0.4.0" # x-release-please-version

  compartment_ocid                     = var.compartment_ocid
  tenancy_ocid                         = var.tenancy_ocid
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]

  # Optional (strongly recommended): $1 monthly OCI Budget with actual-spend and forecast-spend alerts targeting the Target Compartment
  budget_alert_email = "alerts@example.com"
}
```

See [examples/complete](https://github.com/michxymi/terraform-oci-hermes/blob/main/examples/complete/README.md) for a runnable end-to-end configuration, sanitized `terraform.tfvars.example`, and the full [Manual Live-OCI Smoke Verification Checklist](https://github.com/michxymi/terraform-oci-hermes/blob/main/examples/complete/README.md#manual-live-oci-smoke-verification-checklist).

## Sizing & Split-Deployment Topologies

OCI PAYG accounts provide a monthly Always Free allowance of up to **4 Ampere A1 OCPUs**, **24 GB RAM**, **200 GB total Block Storage**, **2 VCNs**, and **5 concurrent volume backups tenancy-wide**. Plan-time validations enforce these bounds automatically.

> **Note — PAYG vs. Always Free A1 allowance & idle reclamation:** Running `4` OCPUs / `24` GB RAM (single-host or split `2/12` x 2) requires an OCI **Pay As You Go (PAYG)** account (also required for `$0` NAT/Service Gateways per [ADR-0002](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0002-private-network-and-bastion-only-access.md)). Oracle's live USD Billing Catalog API (SKUs `B93297` for A1 OCPU and `B93298` for A1 Memory) provides **3,000 OCPU-hours and 18,000 GB-hours/month** (`4` OCPUs / `24` GB RAM) free on PAYG tenancies, whereas Oracle's Always Free documentation states **1,500 OCPU-hours and 9,000 GB-hours/month** (`2` OCPUs / `12` GB RAM) for non-PAYG Always Free accounts (`200` GB Block Storage and `5` backups are unchanged; the module's default `2/12` sizing stays within both). Verify your tenancy's limits and usage in OCI Console under **Governance & Administration -> Limits, Quotas and Usage** and **Cost Management**, and strongly consider setting `budget_alert_email` to enable both `$1` **actual-spend** and **forecast-spend** OCI Budget alert rules (`$0` cost). Note also that OCI's 7-day idle-reclamation policy (reclaiming instances whose 95th-percentile CPU, network, and A1 memory utilization all remain `< 20%` over 7 days) primarily targets non-PAYG Free Tier tenancies rather than PAYG accounts.

### Option A: Single Hermes Host — Full PAYG Allowance (`4/24/200`)

The module defaults to half the PAYG allowance (`2` OCPUs, `12` GB RAM, `50` GB Boot Volume + `50` GB Data Volume = `100` GB, `2` weekly backups). To dedicate the full PAYG Always Free envelope to a single Hermes Host:

```hcl
module "hermes" {
  source  = "michxymi/hermes/oci"
  version = "~> 0.4.0" # x-release-please-version

  compartment_ocid                     = var.compartment_ocid
  tenancy_ocid                         = var.tenancy_ocid
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]

  ocpus                   = 4
  memory_in_gbs           = 24
  boot_volume_size_in_gbs = 50
  data_volume_size_in_gbs = 150
  backup_retention_count  = 4
}
```

### Option B: Split Two-Host Composition (`2/12/100` x 2) Sharing Network & Bastion

One module call always manages one Hermes Host so independent agents keep isolated Data Volumes, Vaults, and lifecycles ([ADR-0004](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0004-decoupled-data-volume-and-custom-always-free-backups.md)). To run two independent Hermes Hosts inside one PAYG Always Free envelope without consuming both VCNs or exceeding the tenancy-wide 5-backup cap, compose two module calls sharing the first deployment's VCN, private subnet, and OCI Bastion:

```hcl
module "hermes_primary" {
  source  = "michxymi/hermes/oci"
  version = "~> 0.4.0" # x-release-please-version

  name_prefix                          = "hermes-a"
  compartment_ocid                     = var.compartment_ocid
  tenancy_ocid                         = var.tenancy_ocid
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]

  # Defaults: 2 OCPUs, 12 GB RAM, 50 GB Boot + 50 GB Data, 2 weekly backups
}

module "hermes_secondary" {
  source  = "michxymi/hermes/oci"
  version = "~> 0.4.0" # x-release-please-version

  name_prefix      = "hermes-b"
  compartment_ocid = var.compartment_ocid
  tenancy_ocid     = var.tenancy_ocid
  hermes_image     = "docker.io/nousresearch/hermes-agent:v1.0.0"

  # Reuse the shared VCN, private subnet, and OCI Bastion from the primary deployment
  existing_vcn_id     = module.hermes_primary.vcn_id
  existing_subnet_id  = module.hermes_primary.private_subnet_id
  existing_bastion_id = module.hermes_primary.bastion_id

  # Defaults: 2 OCPUs, 12 GB RAM, 50 GB Boot + 50 GB Data, 2 weekly backups
  # Combined tenancy usage: 4 OCPUs, 24 GB RAM, 200 GB storage, 1 VCN, 4 backups (2 x 2 <= 5)
}
```

## Out-of-Band Agent Secrets & Day-0 Onboarding

Terraform never accepts Agent Secret values as variables or writes them into state, `cloud-init`, or `/opt/data`.

1. **Initial Day-0 standby:** On first boot with an empty OCI Vault, `/usr/local/libexec/hermes/vault-sync.sh` logs a clean standby notice, removes any stale `secrets.env` and `empty.env` files from `tmpfs`, and skips starting the container without crash-looping or synthesizing an ephemeral `API_SERVER_KEY`.

2. **Create or rotate secrets out-of-band in OCI Vault:** Use the `vault_id` and `vault_master_key_id` outputs with `oci vault secret create-base64` (or `oci vault secret update-base64` on rotation). If you reuse a shared Vault via `existing_vault_id`, you must provide an explicit `vault_secret_names` allowlist so the Hermes Host's IAM policy and sync helper can read only its own secrets.

   - **Optional `API_SERVER_KEY` vs. ephemeral loopback fallback:** Storing `API_SERVER_KEY` in OCI Vault is optional. When `API_SERVER_KEY` is omitted from Vault (and at least one other active Agent Secret is present), `/usr/local/libexec/hermes/vault-sync.sh` generates a 32-byte random hex ephemeral loopback `API_SERVER_KEY` in `tmpfs` for that service lifecycle so upstream Hermes's loopback `api_server` (scheduled cron fires and `/health`) works out of the box without writing keys to `/opt/data`. If you need a stable `API_SERVER_KEY` across restarts, store a value of at least 16 characters in OCI Vault (values shorter than 16 characters fail closed).
   - **Read-only `/opt/data/.env` mask and fail-closed Data Volume guard:** The Quadlet unit bind-mounts a 0-byte read-only `tmpfs` file (`%t/hermes/empty.env`, mode `0444`) over `/opt/data/.env:ro,Z` so upstream `stage2-hook.sh` and runtime tools cannot persist credentials onto the Data Volume and `.env` `override=True` cannot shadow rotated Vault Agent Secrets. Before fetching from OCI Vault, `vault-sync.sh` fails closed (`exit 255`) if `/opt/data/.env`, `/opt/data/.op.env`, or `/opt/data/profiles/*/.env` is a symlink, unreadable, or contains any `KEY=...` / `export KEY=...` assignment (logging file paths and variable names only—never values). A 0-byte regular `/opt/data/.env` Podman mountpoint stub and comment-only files are allowed.

3. **Activate Hermes:** Connect via OCI Bastion Managed SSH and restart the rootless user service so secrets are fetched over the Service Gateway into `/run/user/<uid>/hermes/secrets.env` (`tmpfs`, mode `0600`) alongside `/run/user/<uid>/hermes/empty.env` (`tmpfs`, mode `0444`):

   ```bash
   sudo -u hermes \
     XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
     DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u hermes)/bus" \
     systemctl --user restart hermes.service
   ```

4. **Subsequent rebuilds:** When a Hermes Host is replaced while its OCI Vault already contains active Agent Secrets, `hermes.service` fetches secrets and resumes automatically on boot against the preserved Data Volume.

## Opt-In Cloudflare Tunnel & Hermes Mobile

Module Consumers who want Agent Users to connect the official [Hermes Mobile](https://hermesagent.com/docs/user-guide/mobile) app or browser Webapp to a private Hermes Host without installing a VPN client on their phones can opt into Cloudflare Tunnel support ([ADR-0008](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0008-cloudflare-tunnel.md)). When `enable_cloudflare_tunnel` is left at its `false` default, rendered `cloud-init`, Quadlet units, NSG rules, and Vault IAM policies remain byte-for-byte unchanged.

```hcl
module "hermes" {
  source  = "michxymi/hermes/oci"
  version = "~> 0.4.0" # x-release-please-version

  compartment_ocid                     = var.compartment_ocid
  tenancy_ocid                         = var.tenancy_ocid
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.6"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]

  # Opt-in outbound-only Cloudflare Tunnel for Hermes Webapp & Mobile (port 9120 on loopback only)
  enable_cloudflare_tunnel = true
  cloudflared_image        = "docker.io/cloudflare/cloudflared:2026.12.1"

  # Optional overrides (defaults shown):
  # cloudflare_tunnel_token_secret_name = "CLOUDFLARE_TUNNEL_TOKEN"
  # cloudflare_tunnel_edge_cidr_blocks  = ["198.41.192.0/24", "198.41.200.0/24"]
}
```

### 1. Manage Cloudflare Control-Plane Resources Out of Band

Per [ADR-0001](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0001-reusable-terraform-module-architecture.md), this module remains strictly OCI-only with zero Cloudflare provider dependency. In your own Terraform repository or the Cloudflare Dashboard:

- Create a remotely managed named **Cloudflare Tunnel** and record its **Tunnel Token**.
- Add a **Public Hostname** ingress rule routing `https://<your-hostname>` to service `http://127.0.0.1:9120`.
- Create the proxied Cloudflare **DNS CNAME** record pointing `<your-hostname>` to `<tunnel-uuid>.cfargotunnel.com`.
- Configure **Cloudflare WAF and rate-limiting rules** protecting `https://<your-hostname>` before exposing the endpoint on the internet.

### 2. Configure Hermes Webapp, `hermes-mobile-app-connector`, and Nous Portal OAuth First

Because application settings live on the decoupled Data Volume (`/opt/data`), Terraform does not modify Hermes's `config.yaml`. Configure Webapp authentication **before** bringing up `cloudflared.service` so `https://<your-hostname>` is gated from the first second it comes online. Per the [Hermes Mobile guide](https://hermesagent.com/docs/user-guide/mobile):

1. Log into Nous Portal (`hermes auth add nous`) **and** register the Webapp OAuth callback client (`hermes webapp register --public-url https://<your-hostname>`), which saves `/opt/data/webapp/sign-in-registration.json` without touching the read-only `/opt/data/.env` mask. Non-loopback Webapp binds (`0.0.0.0:9120`) fail closed without a registered auth provider.
2. Enable `hermes-mobile-app-connector` (`hermes plugins enable hermes-mobile-app-connector`) and configure `webapp.enabled: true`, `webapp.host: "0.0.0.0"`, `webapp.port: 9120`, and `webapp.public_url: "https://<your-hostname>"` via `hermes config set` on `/opt/data/config.yaml`. *(For custom OpenAI-compatible LLM endpoints, store the API key in OCI Vault and configure `providers.<name>.base_url`, `providers.<name>.key_env`, `providers.<name>.type`, and `model.provider` via `hermes config set`.)*
3. Restart `hermes.service` and confirm `curl -is http://127.0.0.1:9120/` returns `302 Found` redirecting to `/auth/login?provider=nous`.

### 3. Store and Rotate the Tunnel Token Out of Band in OCI Vault

The **Tunnel Token** is distinct from an **Agent Secret** and is never passed as a Terraform variable or written to Terraform state, instance metadata, or disk ([ADR-0003](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0003-out-of-band-vault-secrets-via-instance-principal-and-tmpfs.md), [ADR-0008](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0008-cloudflare-tunnel.md)):

- **Day-0 standby & secret isolation:** Before the Tunnel Token is created in OCI Vault, `cloudflared.service` enters a clean Day-0 standby state without crash-looping. Conversely, if the Tunnel Token is the only active secret in Vault, `hermes.service` explicitly excludes `cloudflare_tunnel_token_secret_name` (via `/usr/local/libexec/hermes/vault-sync-filtered.sh`) and remains in clean Day-0 standby. Plan-time validation rejects including `cloudflare_tunnel_token_secret_name` inside `vault_secret_names` and caps `vault_secret_names` at `48` distinct entries when enabled (`49` when disabled) to stay within OCI's 50-statement IAM policy limit. When `vault_secret_names` is non-empty, the module automatically appends a single targeted read statement for the Tunnel Token.

- **Create the Tunnel Token out of band:** Store the token in OCI Vault under `output.cloudflare_tunnel_token_secret_name` (default `CLOUDFLARE_TUNNEL_TOKEN`; override per module call if multiple Hermes Hosts share one Vault) using `oci vault secret create-base64`, wait ~15 seconds for OCI Vault to transition the secret from `CREATING` to `ACTIVE`, then restart `cloudflared.service` over OCI Bastion Managed SSH:

  ```bash
  cd / && sudo -u cloudflared \
    XDG_RUNTIME_DIR="/run/user/$(id -u cloudflared)" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u cloudflared)/bus" \
    systemctl --user restart cloudflared.service
  ```

  Then connect the official Hermes Mobile app or browser Webapp to `https://<your-hostname>` (without `:9120`) and sign in via Nous Portal OAuth.

- **Rotate without Terraform re-apply or Hermes restart:** Update the secret in OCI Vault with `oci vault secret update-base64`, wait ~15 seconds for `ACTIVE`, and restart only `cloudflared.service` using the command above; `hermes.service` continues running uninterrupted.

- **Declarative host rebuilds:** Toggling `enable_cloudflare_tunnel` or bumping `cloudflared_image` updates `cloud-init` metadata and declaratively replaces the Hermes Host while preserving `/opt/data` and OCI Vault secrets. On boot, `cloudflared.service` automatically fetches the existing Tunnel Token from OCI Vault and reconnects the tunnel.

> **Security boundary — OCI Instance Principal identity:** Because OCI Instance Principal identity (IMDS) is scoped to the compute instance rather than individual Linux UIDs, running `cloudflared` under a dedicated Linux user (`cloudflared`) with its own `0600` `tmpfs` file and excluding `cloudflare_tunnel_token_secret_name` from Hermes's `secrets.env` prevents accidental environment, filesystem, and log exposure rather than creating a separate OCI IAM identity per container. Module Consumers should treat the Hermes Host as a single OCI trust boundary ([ADR-0008](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0008-cloudflare-tunnel.md)).

## Host OS Image Lifecycle

The module keeps the **Hermes container image** (`hermes_image`) and the **Oracle Linux 9 host image** (`host_image_id`) strictly separate ([ADR-0007](https://github.com/michxymi/terraform-oci-hermes/blob/main/docs/adr/0007-drift-free-host-image-lifecycle.md)):

- **`hermes_image` (required):** Explicitly pinned ARM64 Hermes Agent container image reference (version tag or `@sha256` digest) run by the rootless Podman Quadlet.
- **`host_image_id` (optional, default `null`):** Optional OCI compute image OCID (`ocid1.image....`) pinning the Oracle Linux 9 ARM64 host OS image for the Hermes Host.

### Default Unpinned Mode (`host_image_id = null`)

- **Drift-free routine applies:** On initial creation or intentional replacement, Terraform resolves the latest available standard Oracle Linux 9 ARM64 platform image. Subsequent routine `terraform apply` runs (for example, updating `bastion_client_cidr_block_allow_list`, `freeform_tags`, `additional_egress_rules`, or `budget_alert_email`) ignore newer upstream Oracle image releases so your running Hermes Host is never unexpectedly replaced, while `dnf-automatic.timer` continues applying OS security patches in place.

- **On-demand base OS refresh:** To rebuild an unpinned Hermes Host onto the latest Oracle Linux 9 ARM64 platform image (preserving the decoupled Data Volume and OCI Vault Agent Secrets), run:

  ```bash
  terraform apply -replace='module.hermes.oci_core_instance.hermes'
  ```

  Intentional replacements triggered by other changes—such as bumping `hermes_image`—also boot the latest available Oracle Linux 9 ARM64 image automatically.

### Explicit Pinning Mode (`host_image_id` set)

- **Locking down or rolling via GitOps:** Inspect `output.instance_image_id` to see the exact OCI image OCID your Hermes Host booted from, then copy it (or a custom ARM64 Oracle Linux 9 image OCID) into `host_image_id`. When `host_image_id` is set, Terraform skips the OCI platform images lookup API call.
- **Declarative transitions:** Setting, changing, or clearing `host_image_id` (`null` -> `A`, `A` -> `B`, or `A` -> `null`) declaratively plans and executes a Hermes Host replacement onto the target image without manual `-replace` commands, while leaving `boot_volume_size_in_gbs` and `kms_key_id` tracked normally.

## Connecting via OCI Bastion

The module exposes two ready-to-run OCI CLI session commands:

- **Managed SSH (`opc` shell, zero permanent SSH keys):** Use `output.bastion_managed_ssh_command` to create an ephemeral session, then fetch the SSH command with `oci bastion session get --session-id <SESSION_OCID> --query 'data."ssh-metadata".command' --raw-output`.
- **Port-forwarding to the Hermes gateway (port `8642`):** Use `output.bastion_port_forwarding_command` to open an ephemeral tunnel forwarding local port `8642` to `<instance_private_ip>:8642`.

Agent Users interact with Hermes over outbound chat gateways (such as Telegram, Discord, or Slack) or, when opted in, over an outbound-only Cloudflare Tunnel for the Hermes Webapp and Hermes Mobile without exposing any public IP address or inbound OCI port on the Hermes Host.

For step-by-step commands and the end-to-end verification procedure, see [examples/complete/README.md](https://github.com/michxymi/terraform-oci-hermes/blob/main/examples/complete/README.md).

## Development

All repository tooling is pinned as standalone single binaries in `mise.toml` via [mise](https://mise.jdx.dev/).

### Setup

```bash
mise trust
mise install
lefthook install
```

### Verification

Run the unified verification and test suites (the same entrypoints executed by GitHub Actions CI):

```bash
mise run check
mise run test
```

List all available tasks with:

```bash
mise tasks
```

### Commit Messages

This repository enforces [Conventional Commits](https://www.conventionalcommits.org/) via `cocogitto` (`cog`) in both the local `commit-msg` git hook and CI. Open scopes are allowed (for example, `feat: ...`, `fix: ...`, `docs: ...`, `chore(deps): ...`), and merge commits are ignored.

## Reference

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.9.0 |
| oci | >= 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| oci | >= 6.0.0 |
| terraform | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [oci_bastion_bastion.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/bastion_bastion) | resource |
| [oci_budget_alert_rule.forecast](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/budget_alert_rule) | resource |
| [oci_budget_alert_rule.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/budget_alert_rule) | resource |
| [oci_budget_budget.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/budget_budget) | resource |
| [oci_core_instance.hermes](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_instance) | resource |
| [oci_core_nat_gateway.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_nat_gateway) | resource |
| [oci_core_network_security_group.hermes](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group) | resource |
| [oci_core_network_security_group_security_rule.egress_additional](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_tcp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_cloudflare_tunnel_udp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_internet_dns_tcp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_internet_dns_udp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_internet_https](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_internet_ntp_udp](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.egress_osn_https](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.ingress_bastion_hermes_gateway](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_network_security_group_security_rule.ingress_bastion_ssh](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_network_security_group_security_rule) | resource |
| [oci_core_route_table.private](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_route_table) | resource |
| [oci_core_security_list.private](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_security_list) | resource |
| [oci_core_service_gateway.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_service_gateway) | resource |
| [oci_core_subnet.private](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_subnet) | resource |
| [oci_core_vcn.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_vcn) | resource |
| [oci_core_volume.data](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_volume) | resource |
| [oci_core_volume_attachment.data](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_volume_attachment) | resource |
| [oci_core_volume_backup_policy.data](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_volume_backup_policy) | resource |
| [oci_core_volume_backup_policy_assignment.data](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_volume_backup_policy_assignment) | resource |
| [oci_identity_dynamic_group.hermes](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_dynamic_group) | resource |
| [oci_identity_policy.vault_secret_read](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/identity_policy) | resource |
| [oci_kms_key.master](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/kms_key) | resource |
| [oci_kms_vault.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/kms_vault) | resource |
| [oci_logging_log.vcn_flow_logs](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/logging_log) | resource |
| [oci_logging_log_group.vcn_flow_logs](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/logging_log_group) | resource |
| [terraform_data.hermes_image_pin](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [oci_core_images.oracle_linux_9](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_images) | data source |
| [oci_core_services.all_oci_services](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_services) | data source |
| [oci_core_subnet.existing](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_subnet) | data source |
| [oci_identity_availability_domains.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_availability_domains) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| additional\_egress\_rules | Optional list of additional NSG egress rules to allow from the Hermes Host beyond default HTTPS (443), DNS (53 TCP/UDP), NTP (123 UDP), and Oracle Services Network HTTPS (443). | ```list(object({ description = optional(string, "Additional egress rule") destination = string destination_type = optional(string, "CIDR_BLOCK") protocol = string stateless = optional(bool, false) min_port = optional(number) max_port = optional(number) }))``` | `[]` | no |
| availability\_domain | Optional OCI Availability Domain name for the Hermes Host and Data Volume. Defaults to the first available domain in the Target Compartment. | `string` | `null` | no |
| backup\_retention\_count | Number of weekly incremental backups retained by the custom Data Volume backup policy (1 to 4, defaulting to 2 for 14-day retention so even a split two-host deployment remains within OCI's tenancy-wide 5-backup Always Free cap). | `number` | `2` | no |
| bastion\_client\_cidr\_block\_allow\_list | List of IPv4 CIDR blocks permitted to initiate sessions with the managed OCI Bastion (for example, ["203.0.113.10/32"]). Required and non-empty with no wildcard default when creating a managed Bastion. | `list(string)` | `[]` | no |
| bastion\_max\_session\_ttl\_in\_seconds | Maximum session TTL in seconds for the managed OCI Bastion (1800 to 10800). | `number` | `10800` | no |
| boot\_volume\_size\_in\_gbs | Size in GB of the ephemeral Boot Volume for the Hermes Host (at least 50 GB; combined with data\_volume\_size\_in\_gbs must not exceed 200 GB). | `number` | `50` | no |
| budget\_alert\_email | Optional email address for a $1 monthly OCI Budget with both actual-spend and forecast-spend alert rules targeting the Target Compartment. Strongly recommended on PAYG accounts; requires tenancy\_ocid when set. | `string` | `null` | no |
| cloudflare\_tunnel\_edge\_cidr\_blocks | Optional list of IPv4 CIDR blocks for Cloudflare's Anycast tunnel edge endpoints. Used for least-privilege NSG TCP/UDP port 7844 egress to Cloudflare when enable\_cloudflare\_tunnel is true; must be non-empty and valid IPv4 CIDRs when enabled. | `list(string)` | ```[ "198.41.192.0/24", "198.41.200.0/24" ]``` | no |
| cloudflare\_tunnel\_token\_secret\_name | Name of the out-of-band OCI Vault secret storing the Cloudflare Tunnel Token. Must be a trimmed POSIX environment variable identifier (letters, digits, and underscores, starting with a letter or underscore) and must not appear in vault\_secret\_names when enable\_cloudflare\_tunnel is true. | `string` | `"CLOUDFLARE_TUNNEL_TOKEN"` | no |
| cloudflared\_image | Optional explicitly pinned ARM64-compatible cloudflared container image reference (with an explicit version tag or @sha256 digest; empty values, untagged references, and :latest tags are rejected). Required when enable\_cloudflare\_tunnel is true. | `string` | `null` | no |
| compartment\_ocid | OCID of the Target Compartment that bounds all resources provisioned by the module. | `string` | n/a | yes |
| container\_pids\_limit | Maximum number of processes and threads (cgroups v2 PIDs limit) permitted inside the Hermes container on the Hermes Host (integer between 256 and 8192, defaulting to 1024; unlimited / -1 is rejected to preserve bounded-PIDs hardening). | `number` | `1024` | no |
| create\_dynamic\_group | Whether to provision an Instance Principal Dynamic Group matching the Hermes Host instance OCID in the tenancy root. Requires tenancy\_ocid when true; set to false when operating with compartment-only IAM permissions. | `bool` | `true` | no |
| data\_volume\_size\_in\_gbs | Size in GB of the persistent paravirtualized Data Volume for the Hermes Host (at least 50 GB; combined boot\_volume\_size\_in\_gbs + data\_volume\_size\_in\_gbs must not exceed 200 GB). | `number` | `50` | no |
| enable\_cloudflare\_tunnel | Opt-in flag to enable Cloudflare Tunnel support for the Hermes Webapp (loopback-only port 9120 publishing, dedicated rootless cloudflared runtime, and least-privilege Cloudflare edge port 7844 egress). Defaults to false so existing deployments remain byte-for-byte unchanged. | `bool` | `false` | no |
| enable\_vcn\_flow\_logs | Opt-in flag to enable OCI VCN Flow Logs on the private subnet. Defaults to false to protect OCI's 10 GB monthly Always Free Logging allowance. | `bool` | `false` | no |
| existing\_bastion\_id | Optional OCID of an existing OCI Bastion to reuse instead of creating a managed Bastion. | `string` | `null` | no |
| existing\_dynamic\_group\_name | Optional name of an existing OCI Dynamic Group to grant least-privilege Vault read access when create\_dynamic\_group is false. If null while create\_dynamic\_group is false, IAM policy creation is also skipped. | `string` | `null` | no |
| existing\_subnet\_id | Optional OCID of an existing private subnet to reuse instead of creating a managed private subnet and custom security list. Requires existing\_vcn\_id. | `string` | `null` | no |
| existing\_vault\_id | Optional OCID of an existing OCI Vault to reuse instead of creating a managed Standard OCI Vault and software-protected master encryption key. Requires a non-empty vault\_secret\_names allowlist when set. | `string` | `null` | no |
| existing\_vcn\_id | Optional OCID of an existing VCN to reuse instead of creating a managed VCN, NAT Gateway, Service Gateway, and private route table. | `string` | `null` | no |
| freeform\_tags | Optional freeform tags applied to all taggable OCI resources provisioned by the module. | `map(string)` | `{}` | no |
| hermes\_image | Explicitly pinned ARM64-compatible Hermes Agent container image reference (with an explicit version tag or @sha256 digest; empty values, untagged references, and :latest tags are rejected). Separate from host\_image\_id, which pins the Oracle Linux 9 host OS image. | `string` | n/a | yes |
| host\_image\_id | Optional OCI compute image OCID (ocid1.image....) pinning the Oracle Linux 9 ARM64 host OS image for the Hermes Host (separate from hermes\_image, which pins the Hermes Agent container image). Defaults to null, which resolves the latest available standard Oracle Linux 9 ARM64 platform image on initial creation or intentional replacement while ignoring subsequent upstream image releases. | `string` | `null` | no |
| kms\_key\_id | Optional OCI Vault KMS key OCID for customer-managed encryption at rest on the Boot Volume and Data Volume. Defaults to null (Oracle-managed AES-256 encryption at $0). | `string` | `null` | no |
| memory\_in\_gbs | Memory in GB allocated to the Hermes Host (1 to 24 and at least equal to ocpus, defaulting to 12). PAYG tenancies receive 18,000 free GB-hours/month (24 GB; Billing Catalog SKU B93298), whereas Oracle's Always Free documentation states 9,000 GB-hours/month (12 GB) for non-PAYG Always Free accounts; the default of 12 stays within both. | `number` | `12` | no |
| name\_prefix | Prefix applied to display names and DNS labels of resources provisioned by the module. | `string` | `"hermes"` | no |
| ocpus | Number of Ampere A1 Flex OCPUs allocated to the Hermes Host (1 to 4, defaulting to 2). PAYG tenancies receive 3,000 free OCPU-hours/month (4 OCPUs; Billing Catalog SKU B93297), whereas Oracle's Always Free documentation states 1,500 OCPU-hours/month (2 OCPUs) for non-PAYG Always Free accounts; the default of 2 stays within both. | `number` | `2` | no |
| private\_subnet\_cidr\_block | IPv4 CIDR block for the managed private subnet hosting the Hermes Host. | `string` | `"10.0.1.0/24"` | no |
| ssh\_public\_key | Optional SSH public key installed in Hermes Host instance metadata. Defaults to null so administrative access relies exclusively on ephemeral OCI Bastion Managed SSH sessions. | `string` | `null` | no |
| tenancy\_ocid | Optional OCID of the OCI tenancy root. Required when create\_dynamic\_group is true (default) or when budget\_alert\_email is set. | `string` | `null` | no |
| vault\_secret\_names | Optional allowlist of Agent Secret names in OCI Vault that the Hermes Host may read. Each name must be a valid POSIX environment variable identifier (letters, digits, and underscores, starting with a letter or underscore) because it is exported directly into the Hermes container environment. Required and non-empty whenever existing\_vault\_id is set so the Hermes Host cannot read unrelated secrets from a shared Vault. | `list(string)` | `[]` | no |
| vcn\_cidr\_block | IPv4 CIDR block for the managed VCN. | `string` | `"10.0.0.0/16"` | no |
| vcn\_flow\_logs\_retention\_duration | Retention duration in days for opt-in VCN Flow Logs (30 to 180 in 30-day increments). | `number` | `30` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| availability\_domain | OCI Availability Domain hosting the Hermes Host and Data Volume. |
| bastion\_id | OCID of the OCI Bastion targeting the private subnet. |
| bastion\_managed\_ssh\_command | Ready-to-run OCI CLI command to create an ephemeral OCI Bastion Managed SSH session to the Hermes Host. |
| bastion\_port\_forwarding\_command | Ready-to-run OCI CLI command to create an ephemeral OCI Bastion SSH port-forwarding session to the Hermes gateway port (8642). |
| budget\_alert\_rule\_id | OCID of the optional OCI Budget actual-spend alert rule, or null when disabled. |
| budget\_forecast\_alert\_rule\_id | OCID of the optional OCI Budget forecast-spend alert rule, or null when disabled. |
| budget\_id | OCID of the optional $1 monthly OCI Budget targeting the Target Compartment, or null when disabled. |
| cloudflare\_tunnel\_token\_secret\_name | Configured OCI Vault secret name storing the Cloudflare Tunnel Token when Cloudflare Tunnel is enabled, or null when disabled. |
| data\_volume\_backup\_policy\_id | OCID of the custom OCI Volume Backup Policy protecting the Data Volume. |
| data\_volume\_id | OCID of the persistent Data Volume attached to the Hermes Host. |
| dynamic\_group\_id | OCID of the managed Instance Principal Dynamic Group matching the Hermes Host, or null when Dynamic Group creation is disabled. |
| dynamic\_group\_name | Name of the Instance Principal Dynamic Group granted read-only Vault access, or null when Dynamic Group creation is disabled without an existing group name. |
| instance\_id | OCID of the Hermes Host compute instance. |
| instance\_image\_id | OCID of the Oracle Linux 9 ARM64 host OS image that the Hermes Host booted from (either auto-discovered or explicitly pinned via host\_image\_id). |
| instance\_private\_ip | Private IPv4 address of the Hermes Host inside the private subnet. |
| nat\_gateway\_id | OCID of the managed OCI NAT Gateway, or null when reusing an existing VCN. |
| network\_security\_group\_id | OCID of the Hermes Host Network Security Group (NSG). |
| private\_subnet\_cidr\_block | IPv4 CIDR block of the private subnet hosting the Hermes Host. |
| private\_subnet\_id | OCID of the private subnet hosting the Hermes Host. |
| route\_table\_id | OCID of the managed private route table, or null when reusing an existing VCN. |
| security\_list\_id | OCID of the managed private security list (zero ingress; intra-subnet Bastion egress only), or null when reusing an existing subnet. |
| service\_gateway\_id | OCID of the managed OCI Service Gateway, or null when reusing an existing VCN. |
| vault\_iam\_policy\_id | OCID of the least-privilege OCI IAM policy granting the Dynamic Group read-only access to Agent Secrets in the Vault, or null when no Dynamic Group is configured. |
| vault\_id | OCID of the OCI Vault storing Agent Secrets for the Hermes Host. |
| vault\_master\_key\_id | OCID of the managed software-protected AES-256 master encryption key in OCI Vault, or null when reusing an existing Vault. |
| vcn\_flow\_log\_group\_id | OCID of the OCI Logging Log Group for opt-in VCN Flow Logs, or null when disabled. |
| vcn\_flow\_log\_id | OCID of the OCI Logging VCN Flow Log, or null when disabled. |
| vcn\_id | OCID of the VCN hosting the Hermes Host. |
<!-- END_TF_DOCS -->

## License

Copyright 2026 Michael Xymitoulias

Licensed under the [Apache License 2.0](https://github.com/michxymi/terraform-oci-hermes/blob/main/LICENSE). Unless explicitly stated otherwise, any contribution intentionally submitted for inclusion in this repository is licensed under the Apache License 2.0 without additional terms or conditions.
