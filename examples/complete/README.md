# Complete Example

Runnable end-to-end configuration that invokes the root `terraform-oci-hermes` module with a consumer-owned OCI provider block ([ADR-0001](../../docs/adr/0001-reusable-terraform-module-architecture.md)).

## Prerequisites

- An OCI Pay As You Go (PAYG) account with Always Free Ampere A1 and Block Volume capacity in your chosen region.
- [Terraform](https://developer.hashicorp.com/terraform/install) `>= 1.9.0`.
- [OCI CLI](https://docs.oracle.com/en-us/iaas/Content/API/SDKDocs/cliinstall.htm) configured (`~/.oci/config` or environment variables) with permissions to manage networking, compute, block volumes, OCI Bastion, OCI Vault, and tenancy-root Dynamic Groups/Budgets.
- An existing Target Compartment OCID (`compartment_ocid`) and OCI tenancy root OCID (`tenancy_ocid`).
- Your workstation's public IPv4 address in `/32` CIDR notation for `bastion_client_cidr_block_allow_list`.
- A local SSH key pair (for example, `~/.ssh/id_ed25519` and `~/.ssh/id_ed25519.pub`) used only for ephemeral OCI Bastion sessions — never installed permanently on the Hermes Host.

## Running the Complete Example

1. Copy the sanitized variable template and edit `terraform.tfvars` (gitignored; never commit it):

   ```bash
   cp terraform.tfvars.example terraform.tfvars
   ```

2. Initialize, inspect the plan, and apply:

   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

3. Record the key operational outputs for post-apply Agent Secret setup and Bastion access:

   ```bash
   terraform output
   ```

## Sizing: Half-Allowance Default vs. Full PAYG Allowance

By default, this example uses half of OCI's PAYG Always Free allowance (`2/12/100`) so you can safely leave headroom for a second workload or a split two-host topology (Option B: `2/12/100` x 2), or scale a single Hermes Host up to the full PAYG allowance (Option A: `4/24/200`):

| Profile | `ocpus` | `memory_in_gbs` | `boot_volume_size_in_gbs` | `data_volume_size_in_gbs` | Total Storage | `backup_retention_count` |
| ------- | ------- | --------------- | ------------------------- | ------------------------- | ------------- | ------------------------ |
| Half-allowance default (`2/12/100`, or Option B `2/12/100` x 2) | `2` | `12` | `50` | `50` | `100` GB | `2` (14-day weekly) |
| Full PAYG allowance (Option A `4/24/200`) | `4` | `24` | `50` | `150` | `200` GB | `4` (28-day weekly) |

To run a single Hermes Host at full PAYG Always Free capacity, uncomment the full-allowance sizing block in `terraform.tfvars`. Combined `boot_volume_size_in_gbs + data_volume_size_in_gbs` is validated to remain `<= 200` GB, and `backup_retention_count` is capped at `4` to stay within OCI's tenancy-wide 5-backup Always Free limit ([ADR-0004](../../docs/adr/0004-decoupled-data-volume-and-custom-always-free-backups.md)).

> [!NOTE]
> **PAYG vs. Always Free A1 allowance & idle reclamation:** Full `4` OCPU / `24` GB RAM sizing (Option A `4/24/200` or Option B `2/12/100` x 2) requires an OCI **Pay As You Go (PAYG)** account (also required for `$0` NAT/Service Gateways per [ADR-0002](../../docs/adr/0002-private-network-and-bastion-only-access.md)). Oracle's live USD Billing Catalog API (SKUs `B93297` and `B93298`) provides **3,000 OCPU-hours and 18,000 GB-hours/month** (`4/24`) free on PAYG accounts, whereas Oracle's Always Free documentation states **1,500 OCPU-hours and 9,000 GB-hours/month** (`2/12`) for non-PAYG Always Free tenancies (`200` GB Block Storage and `5` backups are unchanged; the default `2/12` sizing stays within both). Verify your tenancy's limits and usage in OCI Console under **Governance & Administration -> Limits, Quotas and Usage** and **Cost Management**, and strongly consider setting `budget_alert_email` in `terraform.tfvars` to provision both `$1` **actual-spend** and **forecast-spend** OCI Budget alert rules (`$0` cost). Note also that OCI's 7-day idle-reclamation policy (reclaiming compute instances whose 95th-percentile CPU, network, and A1 memory utilization all remain `< 20%` over 7 days) primarily targets non-PAYG Free Tier tenancies rather than PAYG accounts.

## Post-Apply Out-of-Band Agent Secret Management

Terraform provisions the Standard OCI Vault, software-protected AES-256 master encryption key, and least-privilege Instance Principal IAM policy, but never accepts or stores Agent Secret values ([ADR-0003](../../docs/adr/0003-out-of-band-vault-secrets-via-instance-principal-and-tmpfs.md)). On Day-0 boot with an empty Vault, `hermes.service` enters a clean standby state instead of crash-looping.

### 1. Populate Agent Secrets in OCI Vault

Each OCI Vault secret's name must match the POSIX environment variable name expected by Hermes (for example, `OPENROUTER_API_KEY`, `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, or `TELEGRAM_BOT_TOKEN`).

```bash
COMPARTMENT_OCID="<TARGET_COMPARTMENT_OCID>"
VAULT_OCID="$(terraform output -raw vault_id)"
KEY_OCID="$(terraform output -raw vault_master_key_id)"

# Create an Agent Secret out-of-band (never stored in Terraform state or on the Data Volume)
oci vault secret create-base64 \
  --compartment-id "${COMPARTMENT_OCID}" \
  --vault-id "${VAULT_OCID}" \
  --key-id "${KEY_OCID}" \
  --secret-name "OPENROUTER_API_KEY" \
  --secret-content-content "$(printf '%s' '<YOUR_SECRET_VALUE>' | base64 -w0)"
```

Repeat `oci vault secret create-base64` for every additional Agent Secret required by your Hermes configuration.

- **Optional `API_SERVER_KEY` vs. ephemeral loopback fallback:** You do not need to create `API_SERVER_KEY` in OCI Vault for Day-0 onboarding. Whenever at least one active Agent Secret exists in Vault without `API_SERVER_KEY`, `/usr/local/libexec/hermes/vault-sync.sh` synthesizes a 32-byte random hex ephemeral loopback `API_SERVER_KEY` in `tmpfs` so upstream Hermes's loopback `api_server` (cron fires and `/health`) runs without writing to `/opt/data`. If you want a stable key across restarts, store `API_SERVER_KEY` (`>= 16` characters) in OCI Vault; shorter Vault values fail closed.
- **Fail-closed Data Volume dotenv guard:** Before starting Hermes, `vault-sync.sh` verifies that `/opt/data/.env`, `/opt/data/.op.env`, and `/opt/data/profiles/*/.env` contain zero `KEY=...` / `export KEY=...` assignments, symlinks, or unreadable files (a 0-byte regular `/opt/data/.env` Podman mountpoint stub and comment-only files are permitted). If you attach an existing Data Volume containing legacy `.env` credentials, migrate them to OCI Vault and delete or truncate the persisted file before restarting `hermes.service`.

### 2. Transition from Day-0 Standby to Active Operation

After connecting to the Hermes Host via OCI Bastion Managed SSH (see below), restart the rootless user service so `/usr/local/libexec/hermes/vault-sync.sh` fetches the newly created Agent Secrets into `tmpfs` and launches the Hermes container:

```bash
sudo -u hermes \
  XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
  DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u hermes)/bus" \
  systemctl --user restart hermes.service
```

### 3. Rotate an Existing Agent Secret

Update the secret version out-of-band in OCI Vault and restart `hermes.service` on the Hermes Host — no Terraform re-apply is needed:

```bash
SECRET_OCID="$(oci vault secret list \
  --compartment-id "${COMPARTMENT_OCID}" \
  --vault-id "${VAULT_OCID}" \
  --name "OPENROUTER_API_KEY" \
  --lifecycle-state ACTIVE \
  --query 'data[0].id' \
  --raw-output)"

oci vault secret update-base64 \
  --secret-id "${SECRET_OCID}" \
  --secret-content-content "$(printf '%s' '<NEW_SECRET_VALUE>' | base64 -w0)"
```

Then restart `hermes.service` on the Hermes Host using the command above so the fresh secret is loaded into `tmpfs`.

## Connecting via OCI Bastion

The Hermes Host has no public IP address and no permanent SSH authorized keys by default ([ADR-0002](../../docs/adr/0002-private-network-and-bastion-only-access.md)). On a fresh boot, allow a few minutes for the Oracle Cloud Agent **Bastion** plugin to reach `RUNNING`; after a new session transitions to `ACTIVE`, wait ~5–10 seconds for key propagation (and pass `-o IdentitiesOnly=yes` if your SSH agent holds multiple keys).

### Managed SSH Session (Administrative Shell as `opc`)

1. Run the output command to create an ephemeral session:

   ```bash
   SESSION_OCID="$(eval "$(terraform output -raw bastion_managed_ssh_command) --query 'data.id' --raw-output")"
   ```

2. Wait until the session state becomes `ACTIVE`, then retrieve and run the generated SSH command (replacing `<privateKey>` with `~/.ssh/id_ed25519`):

   ```bash
   oci bastion session get \
     --session-id "${SESSION_OCID}" \
     --query 'data."ssh-metadata".command' \
     --raw-output
   ```

### Port-Forwarding Session to the Hermes Gateway (Port `8642`)

1. Run the port-forwarding output command to create an ephemeral tunnel session:

   ```bash
   PF_SESSION_OCID="$(eval "$(terraform output -raw bastion_port_forwarding_command) --query 'data.id' --raw-output")"
   ```

2. Retrieve the SSH tunnel command once `ACTIVE`, replace `<privateKey>` with `~/.ssh/id_ed25519` and `<localPort>` with `8642`, and connect:

   ```bash
   oci bastion session get \
     --session-id "${PF_SESSION_OCID}" \
     --query 'data."ssh-metadata".command' \
     --raw-output
   ```

   Once the tunnel is open, the Hermes gateway is reachable locally at `http://127.0.0.1:8642`.

## Opt-In Cloudflare Tunnel & Hermes Mobile Onboarding

By default, Cloudflare Tunnel support is disabled (`enable_cloudflare_tunnel = false`) and the Hermes Host exposes zero public endpoints. To connect the official [Hermes Mobile](https://hermesagent.com/docs/user-guide/mobile) app and browser Webapp over an outbound-only Cloudflare Tunnel ([ADR-0008](../../docs/adr/0008-cloudflare-tunnel.md)):

### 1. Enable Cloudflare Tunnel in `terraform.tfvars`

Uncomment the opt-in Cloudflare Tunnel block in `terraform.tfvars` with an explicitly pinned ARM64 `cloudflared_image` (`:latest` is rejected) and apply:

```hcl
enable_cloudflare_tunnel            = true
cloudflared_image                   = "docker.io/cloudflare/cloudflared:2026.12.1"
cloudflare_tunnel_token_secret_name = "CLOUDFLARE_TUNNEL_TOKEN"
# Optional: override only if Cloudflare expands its Anycast tunnel edge IPv4 ranges
# cloudflare_tunnel_edge_cidr_blocks = ["198.41.192.0/24", "198.41.200.0/24"]
```

Toggling `enable_cloudflare_tunnel` or bumping `cloudflared_image` updates `cloud-init` metadata and declaratively replaces the Hermes Host while preserving `/opt/data` and all OCI Vault secrets. On first boot without the Tunnel Token in OCI Vault, `cloudflared.service` enters a clean Day-0 standby state without crash-looping.

### 2. Configure Cloudflare Out of Band

Per [ADR-0001](../../docs/adr/0001-reusable-terraform-module-architecture.md), this example and root module remain strictly OCI-only. In your own Cloudflare Terraform configuration or the Cloudflare Dashboard:

1. Create a remotely managed named **Cloudflare Tunnel** and copy its **Tunnel Token**.
2. Add a **Public Hostname** ingress rule routing `https://<your-hostname>` to service `http://127.0.0.1:9120`.
3. Create the proxied **DNS CNAME** record pointing `<your-hostname>` to `<tunnel-uuid>.cfargotunnel.com`.
4. Add **Cloudflare WAF and rate-limiting rules** covering `https://<your-hostname>` before exposing the Webapp on the public internet.

### 3. Configure Hermes Webapp, `hermes-mobile-app-connector`, and Nous Portal OAuth First

Hermes application configuration lives on the persistent Data Volume (`/opt/data`) and is managed outside Terraform. Configure Webapp authentication **before** activating `cloudflared.service` so `https://<your-hostname>` is gated from the first second it comes online. Per the [Hermes Mobile guide](https://hermesagent.com/docs/user-guide/mobile):

1. Connect via OCI Bastion Managed SSH, log into Nous Portal, **and** register the Webapp OAuth callback client (non-loopback Webapp binds on `0.0.0.0:9120` fail closed until an auth provider is registered; `hermes webapp register` writes `/opt/data/webapp/sign-in-registration.json` without touching `/opt/data/.env`):

   ```bash
   cd / && sudo -u hermes XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
     podman exec -it hermes hermes auth add nous

   cd / && sudo -u hermes XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
     podman exec hermes hermes webapp register \
       --public-url "https://<your-hostname>" \
       --name oci-hermes

   cd / && sudo -u hermes XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
     podman exec -it hermes hermes plugins enable hermes-mobile-app-connector
   ```

2. Enable the Webapp on container port `9120` (published exclusively to host loopback `127.0.0.1:9120` by the Hermes Quadlet) via `hermes config set`:

   ```bash
   cd / && sudo -u hermes XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
     podman exec hermes sh -c '
       hermes config set webapp.enabled true &&
       hermes config set webapp.host 0.0.0.0 &&
       hermes config set webapp.port 9120 &&
       hermes config set webapp.public_url "https://<your-hostname>"
     '
   ```

   *(To configure a custom OpenAI-compatible LLM endpoint, store its API key out of band in OCI Vault and run `hermes config set providers.<name>.base_url ...`, `providers.<name>.key_env ...`, `providers.<name>.type openai`, and `model.provider custom:<name>`.)*

3. Restart `hermes.service` and confirm loopback `9120` responds with an OAuth redirect (`HTTP/1.1 302 Found` → `/auth/login?provider=nous`) before bringing up the tunnel:

   ```bash
   cd / && sudo -u hermes \
     XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
     DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u hermes)/bus" \
     systemctl --user restart hermes.service

   curl -is http://127.0.0.1:9120/ | head -n 10
   ```

### 4. Store the Tunnel Token in OCI Vault and Activate `cloudflared.service`

Create the Tunnel Token out of band in OCI Vault using the `cloudflare_tunnel_token_secret_name`, `vault_id`, and `vault_master_key_id` outputs — never pass the token to Terraform or store it on `/opt/data`:

```bash
COMPARTMENT_OCID="<TARGET_COMPARTMENT_OCID>"
VAULT_OCID="$(terraform output -raw vault_id)"
KEY_OCID="$(terraform output -raw vault_master_key_id)"
TUNNEL_SECRET_NAME="$(terraform output -raw cloudflare_tunnel_token_secret_name)"

oci vault secret create-base64 \
  --compartment-id "${COMPARTMENT_OCID}" \
  --vault-id "${VAULT_OCID}" \
  --key-id "${KEY_OCID}" \
  --secret-name "${TUNNEL_SECRET_NAME}" \
  --secret-content-content "$(printf '%s' '<YOUR_CLOUDFLARE_TUNNEL_TOKEN>' | base64 -w0)"
```

Wait ~15 seconds for OCI Vault to transition the new secret from `CREATING` to `ACTIVE`, then restart the dedicated rootless `cloudflared.service` user unit on the Hermes Host so `/usr/local/libexec/cloudflared/vault-sync.sh` fetches the Tunnel Token into `/run/user/<uid>/cloudflared/token.env` (`tmpfs`, mode `0600`):

```bash
cd / && sudo -u cloudflared \
  XDG_RUNTIME_DIR="/run/user/$(id -u cloudflared)" \
  DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u cloudflared)/bus" \
  systemctl --user restart cloudflared.service
```

Then connect the official Hermes Mobile app or browser Webapp to `https://<your-hostname>` (without `:9120`) and sign in via Nous Portal OAuth.

### 5. Rotate the Tunnel Token Without Terraform Re-Apply or Hermes Restart

To rotate a Cloudflare Tunnel Token, update the secret out of band in OCI Vault, wait ~15 seconds for `ACTIVE`, and restart only `cloudflared.service` — `terraform apply` and `hermes.service` restarts are not required:

```bash
TUNNEL_SECRET_NAME="$(terraform output -raw cloudflare_tunnel_token_secret_name)"
TUNNEL_SECRET_OCID="$(oci vault secret list \
  --compartment-id "${COMPARTMENT_OCID}" \
  --vault-id "${VAULT_OCID}" \
  --name "${TUNNEL_SECRET_NAME}" \
  --lifecycle-state ACTIVE \
  --query 'data[0].id' \
  --raw-output)"

oci vault secret update-base64 \
  --secret-id "${TUNNEL_SECRET_OCID}" \
  --secret-content-content "$(printf '%s' '<NEW_CLOUDFLARE_TUNNEL_TOKEN>' | base64 -w0)"
```

Then restart `cloudflared.service` on the Hermes Host using the `systemctl --user restart cloudflared.service` command above.

> [!NOTE]
> **OCI Instance Principal security boundary:** Because OCI Instance Principal identity (IMDS) is scoped to the compute instance rather than individual Linux UIDs, isolating `cloudflared` under a separate Linux user (`cloudflared`) with its own `0600` `tmpfs` file and excluding `cloudflare_tunnel_token_secret_name` from Hermes's `secrets.env` prevents accidental environment, filesystem, and log exposure rather than creating a separate OCI IAM identity per container. Treat the Hermes Host as a single OCI trust boundary ([ADR-0008](../../docs/adr/0008-cloudflare-tunnel.md)).

## Manual Live-OCI Smoke Verification Checklist

Automated live cloud provisioning is intentionally excluded from GitHub Actions CI because OCI Always Free quotas are tight per tenancy. Run the following checklist manually against a real OCI deployment of this example to verify every security and lifecycle guarantee end to end.

### 1. OCI Bastion Managed SSH & Port-Forwarding (Port `8642`)

- [ ] Confirm `terraform output -raw instance_private_ip` returns a private subnet IPv4 address and the instance has no public IP in OCI Console / CLI.
- [ ] Create a Managed SSH session using `terraform output -raw bastion_managed_ssh_command` and verify login succeeds as `opc` with zero permanent entries in `~opc/.ssh/authorized_keys` (other than the ephemeral OCI Bastion session key).
- [ ] Create a port-forwarding session using `terraform output -raw bastion_port_forwarding_command`, open the local tunnel on port `8642`, and confirm `curl -fsS http://127.0.0.1:8642/health` returns HTTP `200` from the Hermes gateway once active.

### 2. Host OS Hardening Checks (on the Hermes Host via Bastion)

- [ ] **Enforcing SELinux:** Run `getenforce` and confirm output is `Enforcing`, and confirm `/etc/selinux/config` sets `SELINUX=enforcing`.
- [ ] **`firewalld` lockdown:** Run `sudo firewall-cmd --zone=public --list-all` and confirm `target: DROP`, default `ssh`/`cockpit`/`dhcpv6-client` services are removed, and rich rules allow only TCP `22` and TCP `8642` from the private subnet CIDR.
- [ ] **Unattended security updates:** Run `systemctl is-active dnf-automatic.timer` (expect `active`) and inspect `/etc/dnf/automatic.conf` (`upgrade_type = security`, `apply_updates = yes`).
- [ ] **Bounded `journald`:** Confirm `/etc/systemd/journald.conf.d/99-hermes.conf` exists with `SystemMaxUse=256M`, `RuntimeMaxUse=64M`, `MaxRetentionSec=14day`, and `Compress=yes`.

### 3. Day-0 Standby-to-Active Transition

- [ ] Before adding any Agent Secrets to OCI Vault, inspect the `hermes` user journal on the Hermes Host:

  ```bash
  sudo journalctl _UID="$(id -u hermes)" --no-pager | grep hermes-vault-sync
  ```

  Confirm `[hermes-vault-sync] Day-0 standby: zero active matching Agent Secrets found in OCI Vault ...` is logged, `hermes.service` is NOT in a failed/crash-loop state, neither `/run/user/$(id -u hermes)/hermes/secrets.env` nor `/run/user/$(id -u hermes)/hermes/empty.env` exists, and no ephemeral `API_SERVER_KEY` notice was emitted.

- [ ] Populate at least one Agent Secret in OCI Vault out-of-band using `oci vault secret create-base64`.

- [ ] Restart `hermes.service` on the Hermes Host:

  ```bash
  sudo -u hermes \
    XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$(id -u hermes)/bus" \
    systemctl --user restart hermes.service
  ```

- [ ] Confirm `hermes.service` transitions to `active (running)` and the journal records `[hermes-vault-sync] Loaded <N> active Agent Secret(s) from OCI Vault ... into tmpfs`.

### 4. Vault `tmpfs` Secret Fetch Over the Service Gateway

- [ ] Confirm the fetched environment file (`0600`) and read-only mask file (`0444`, 0 bytes) both live on `tmpfs` owned by `hermes:hermes` inside the `0700` runtime directory:

  ```bash
  HERMES_UID="$(id -u hermes)"
  sudo stat -c '%U:%G %a %s %n' \
    "/run/user/${HERMES_UID}/hermes" \
    "/run/user/${HERMES_UID}/hermes/secrets.env" \
    "/run/user/${HERMES_UID}/hermes/empty.env"
  sudo stat -f -c '%T' "/run/user/${HERMES_UID}/hermes"
  ```

  Expect `hermes:hermes 700` on the directory, `hermes:hermes 600` on `secrets.env`, `hermes:hermes 444 0` on `empty.env`, and filesystem type `tmpfs`.

- [ ] Confirm upstream `stage2-hook.sh` wrote zero secrets to `/opt/data` and that `/opt/data/.env` on the Data Volume is absent or a 0-byte regular Podman mountpoint stub (with zero non-empty `.env` or `.op.env` files):

  ```bash
  sudo find /opt/data -maxdepth 3 \( -name '.env' -o -name '.op.env' \) -exec stat -c '%F %s %n' {} +
  ```

  Expect either empty output or only `regular empty file 0 /opt/data/.env`.

- [ ] Confirm out-of-band Agent Secret rotation takes effect without `.env` shadowing: update an active secret in OCI Vault with `oci vault secret update-base64`, restart `hermes.service`, and verify the updated value is reflected in `/run/user/$(id -u hermes)/hermes/secrets.env` and the running container environment while `/opt/data/.env` remains 0 bytes.

- [ ] Confirm OCI Vault and OS package traffic traverses the private OCI Service Gateway (no public IP on the Hermes Host; private route table routes `All <Region> Services In Oracle Services Network` to the Service Gateway).

### 5. Rootless Podman Quadlet Execution

- [ ] Confirm the Hermes container runs under the unprivileged `hermes` user with lingering enabled (`loginctl show-user hermes -p Linger` returns `Linger=yes`) and no root container daemon is running (`sudo podman ps` shows no Hermes container).

- [ ] Inspect the running container security posture as `hermes` ([ADR-0005](../../docs/adr/0005-rootless-s6-overlay-userns-and-minimal-capabilities.md)):

  ```bash
  cd / && sudo -u hermes \
    XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
    podman inspect hermes | jq '.[0] | {
      User: .Config.User,
      UsernsMode: .HostConfig.UsernsMode,
      CapDrop: .HostConfig.CapDrop,
      CapAdd: .HostConfig.CapAdd,
      SecurityOpt: .HostConfig.SecurityOpt,
      Memory: .HostConfig.Memory,
      ShmSize: .HostConfig.ShmSize,
      PidsLimit: .HostConfig.PidsLimit,
      Binds: .HostConfig.Binds
    }'
  ```

  Confirm:
  - `User` is `0:0` (container PID 1 mapped to an unprivileged host subordinate UID inside the rootless user namespace)
  - `UsernsMode` is `keep-id:uid=10000,gid=10000`
  - `CapDrop`/`CapAdd` drop all non-allowlisted capabilities (Podman 5 normalizes `--cap-drop ALL --cap-add CHOWN DAC_OVERRIDE FOWNER KILL SETGID SETUID` against its default capability set, showing the dropped defaults in `CapDrop` and `CapAdd: []`)
  - `SecurityOpt` includes `no-new-privileges`
  - `Memory`, `ShmSize` (`1073741824` bytes / `1024m` at the default 12 GB Hermes Host sizing), and `PidsLimit` (`1024` default) are bounded
  - `/opt/data` is bind-mounted with plain SELinux `:Z` relabeling (explicitly without `:U`) and no host Podman or Docker socket is mounted.

- [ ] Verify live `s6-overlay` supervision, UID `10000` privilege drop, runtime directory permissions, and Data Volume host ownership:

  ```bash
  cd / && sudo -u hermes \
    XDG_RUNTIME_DIR="/run/user/$(id -u hermes)" \
    podman exec hermes sh -c '
      ps -eo pid,user,uid,comm,args
      for pid in $(pgrep -u 10000); do
        printf "=== PID %s ===\n" "$pid"
        grep -E "^(Name|Uid|Gid|CapEff|CapPrm):" "/proc/${pid}/status"
      done
      stat -c "%U:%G %a %n" /tmp/hermes-runtime /run/hermes-service
    '
  sudo stat -c '%U:%G %a %n' /opt/data
  ```

  Confirm:
  - PID `1` is `s6-svscan` running as container UID `0`
  - The running `hermes` gateway process and the unprivileged `s6-svscan /run/hermes-service` supervisor process run as `hermes` (container UID `10000`) with `CapEff: 0000000000000000` (and `CapPrm: 0000000000000000`)
  - `/tmp/hermes-runtime` reports `hermes:hermes 700`
  - `/run/hermes-service` reports `hermes:hermes 755` and is actively supervised by the unprivileged `s6-svscan /run/hermes-service` process shown in `ps`
  - `/opt/data` on the Hermes Host is owned by host `hermes:hermes` (not a subordinate UID).

### 6. Data Volume State Persistence Across Hermes Host Replacement

- [ ] Write and flush a sentinel file to the persistent Data Volume on the Hermes Host:

  ```bash
  cd / && sudo -u hermes sh -c 'printf "persist-check-%s\n" "$(date -u +%Y%m%dT%H%M%SZ)" > /opt/data/.smoke-persistence-check' && sync
  sudo cat /opt/data/.smoke-persistence-check
  ```

- [ ] Replace only the Hermes Host compute instance (leaving the decoupled Data Volume and OCI Vault untouched):

  ```bash
  terraform apply -replace='module.hermes.oci_core_instance.hermes'
  ```

- [ ] Wait for bootstrap on the replacement Hermes Host (`sudo cloud-init status --wait`), connect via a fresh OCI Bastion Managed SSH session, and verify:
  - `/etc/fstab` mounts the existing Data Volume UUID at `/opt/data` without reformatting (`sudo grep -i 'Preserving existing' /var/log/cloud-init-output.log`).
  - `/opt/data/.smoke-persistence-check` still exists with identical contents.
  - Because OCI Vault already holds active Agent Secrets, `hermes.service` starts automatically on boot without manual intervention.

- [ ] Remove the temporary sentinel file (`sudo rm -f /opt/data/.smoke-persistence-check`) and tear down test resources with `terraform destroy` when finished.

### 7. Opt-In Cloudflare Tunnel & Hermes Mobile (when `enable_cloudflare_tunnel = true`)

Run these additional checks after enabling `enable_cloudflare_tunnel = true` with a pinned `cloudflared_image`:

- [ ] **Day-0 standby before populating the Tunnel Token:** Before creating the Tunnel Token secret in OCI Vault, inspect the `cloudflared` user journal on the Hermes Host:

  ```bash
  sudo journalctl _UID="$(id -u cloudflared)" --no-pager | grep cloudflared-vault-sync
  ```

  Confirm `[cloudflared-vault-sync] Day-0 standby: no active secret named '<TUNNEL_TOKEN_SECRET_NAME>' found in OCI Vault ...` is logged, `cloudflared.service` is NOT in a failed/crash-loop state, and `/run/user/$(id -u cloudflared)/cloudflared/token.env` does not exist. (If testing before adding Agent Secrets, also confirm that populating only the Tunnel Token leaves `hermes.service` in clean Day-0 standby.)

- [ ] **Day-0 standby-to-active transition & `tmpfs` token permissions:** Create the Tunnel Token out of band in OCI Vault under `$(terraform output -raw cloudflare_tunnel_token_secret_name)`, restart `cloudflared.service`, and verify the journal logs `[cloudflared-vault-sync] Loaded Tunnel Token secret '<TUNNEL_TOKEN_SECRET_NAME>' from OCI Vault ... into tmpfs` and `tmpfs` ownership/permissions are enforced:

  ```bash
  CF_UID="$(id -u cloudflared)"
  sudo stat -c '%U:%G %a %n' \
    "/run/user/${CF_UID}/cloudflared" \
    "/run/user/${CF_UID}/cloudflared/token.env"
  sudo stat -f -c '%T' "/run/user/${CF_UID}/cloudflared"
  sudo -u hermes test -r "/run/user/${CF_UID}/cloudflared/token.env" && echo UNEXPECTED || echo ISOLATED
  ```

  Expect `cloudflared:cloudflared 700` on the directory, `cloudflared:cloudflared 600` on `token.env`, filesystem type `tmpfs`, and `ISOLATED` from the `hermes` read check.

- [ ] **Tunnel Token excluded from Hermes container environment:** Verify neither Hermes's `tmpfs` `secrets.env` nor the running `hermes` container environment contains `TUNNEL_TOKEN` or the configured Tunnel Token secret name (substitute your custom name if overriding `CLOUDFLARE_TUNNEL_TOKEN`):

  ```bash
  HERMES_UID="$(id -u hermes)"
  sudo grep -E '^(CLOUDFLARE_TUNNEL_TOKEN|TUNNEL_TOKEN)=' "/run/user/${HERMES_UID}/hermes/secrets.env" && echo UNEXPECTED || echo EXCLUDED
  cd / && sudo -u hermes \
    XDG_RUNTIME_DIR="/run/user/${HERMES_UID}" \
    podman exec hermes sh -c 'env | grep -E "^(CLOUDFLARE_TUNNEL_TOKEN|TUNNEL_TOKEN)=" && echo UNEXPECTED || echo EXCLUDED'
  ```

  Expect `EXCLUDED` from both commands.

- [ ] **Hardened rootless `cloudflared` Podman Quadlet posture:** Confirm lingering is enabled (`loginctl show-user cloudflared -p Linger` returns `Linger=yes`), subordinate ID ranges do not overlap `hermes` (`grep -E '^(hermes|cloudflared):' /etc/subuid /etc/subgid`), no root container daemon runs `cloudflared` (`sudo podman ps`), and inspect the running container posture ([ADR-0008](../../docs/adr/0008-cloudflare-tunnel.md)):

  ```bash
  cd / && sudo -u cloudflared \
    XDG_RUNTIME_DIR="/run/user/$(id -u cloudflared)" \
    podman inspect cloudflared | jq '.[0] | {
      NetworkMode: .HostConfig.NetworkMode,
      ReadonlyRootfs: .HostConfig.ReadonlyRootfs,
      CapDrop: .HostConfig.CapDrop,
      CapAdd: .HostConfig.CapAdd,
      SecurityOpt: .HostConfig.SecurityOpt,
      Memory: .HostConfig.Memory,
      PidsLimit: .HostConfig.PidsLimit,
      Binds: .HostConfig.Binds,
      Mounts: [.Mounts[] | {Type, Destination, RW}]
    }'
  ```

  Confirm:
  - `NetworkMode` is `host`
  - `ReadonlyRootfs` is `true`
  - `CapDrop` drops all capabilities (`ALL` or normalized default list) and `CapAdd` is empty (`[]`)
  - `SecurityOpt` includes `no-new-privileges`
  - `Memory` (`268435456` bytes / `256m` at the default 12 GB Hermes Host sizing; `min(256, floor(memory_in_gbs * 64))` MiB) and `PidsLimit` (`256`) are bounded
  - Zero `/opt/data` bind mounts and zero host container sockets (`Binds` is `[]` or `null`, and `Mounts` lists only the bounded ephemeral `tmpfs` mounts at `/tmp` and `/var/run`).

- [ ] **Loopback-only Webapp port `9120` binding & zero inbound OCI rules:** Verify port `9120` is bound strictly to `127.0.0.1` and never exposed in `firewalld`, the private subnet Security List, the Hermes Host NSG, or OCI Bastion:

  ```bash
  sudo ss -tlnp | grep ':9120'
  sudo firewall-cmd --zone=public --list-all
  ```

  Confirm `ss` reports `127.0.0.1:9120` (never `0.0.0.0:9120` or `[::]:9120`), `firewalld` permits only TCP `22` and TCP `8642` from the private subnet CIDR, and `curl -fsS -I http://127.0.0.1:9120/` responds locally once Hermes Webapp is enabled on `/opt/data/config.yaml`.

- [ ] **Cloudflare Tunnel, token rotation, & Hermes Mobile end-to-end connectivity:**
  - Confirm the tunnel status is **Healthy** in the Cloudflare Dashboard (and `sudo journalctl _UID="$(id -u cloudflared)" --no-pager -n 50` shows registered connections to Cloudflare's edge).
  - Open `https://<your-hostname>` in a browser and connect the official Hermes Mobile app on a phone without any VPN client, verifying authentication (for example, Nous Portal OAuth) succeeds.
  - Rotate the Tunnel Token out of band with `oci vault secret update-base64`, restart only `cloudflared.service`, and confirm the tunnel reconnects cleanly while `hermes.service`'s `ActiveEnterTimestamp` remains unchanged.
  - After replacing the Hermes Host (`terraform apply -replace='module.hermes.oci_core_instance.hermes'`), confirm `cloudflared.service` automatically fetches the existing Tunnel Token from OCI Vault and reconnects on boot alongside `hermes.service`.

## Reference

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| terraform | >= 1.9.0 |
| oci | >= 6.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| hermes | ../.. | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| availability\_domain | Optional OCI Availability Domain name for the Hermes Host and Data Volume. Defaults to the first available domain in the Target Compartment. | `string` | `null` | no |
| backup\_retention\_count | Number of weekly incremental backups retained for the Data Volume (1 to 4; defaults to 2 so a split two-host deployment remains within OCI's 5-backup Always Free cap). | `number` | `2` | no |
| bastion\_client\_cidr\_block\_allow\_list | List of IPv4 CIDR blocks permitted to initiate ephemeral OCI Bastion sessions (for example, ["203.0.113.10/32"]). | `list(string)` | n/a | yes |
| boot\_volume\_size\_in\_gbs | Size in GB of the ephemeral Boot Volume for the Hermes Host (minimum 50 GB; combined with data\_volume\_size\_in\_gbs must not exceed 200 GB). | `number` | `50` | no |
| budget\_alert\_email | Optional email address for a $1 monthly OCI Budget with both actual-spend and forecast-spend alert rules targeting the Target Compartment (strongly recommended on PAYG accounts). | `string` | `null` | no |
| cloudflare\_tunnel\_edge\_cidr\_blocks | Optional list of IPv4 CIDR blocks for Cloudflare's Anycast tunnel edge endpoints used for least-privilege NSG TCP/UDP port 7844 egress when enable\_cloudflare\_tunnel is true. | `list(string)` | ```[ "198.41.192.0/24", "198.41.200.0/24" ]``` | no |
| cloudflare\_tunnel\_token\_secret\_name | Name of the out-of-band OCI Vault secret storing the Cloudflare Tunnel Token. Must be a valid POSIX environment variable identifier and distinct from Agent Secret names. | `string` | `"CLOUDFLARE_TUNNEL_TOKEN"` | no |
| cloudflared\_image | Optional explicitly pinned ARM64-compatible cloudflared container image reference (explicit version tag or @sha256 digest; :latest is rejected). Required when enable\_cloudflare\_tunnel is true. | `string` | `null` | no |
| compartment\_ocid | OCID of the Target Compartment that bounds all resources provisioned for the Hermes deployment. | `string` | n/a | yes |
| data\_volume\_size\_in\_gbs | Size in GB of the persistent paravirtualized Data Volume for the Hermes Host (minimum 50 GB; combined boot + data must not exceed 200 GB). | `number` | `50` | no |
| enable\_cloudflare\_tunnel | Opt-in flag to enable Cloudflare Tunnel support for the Hermes Webapp (loopback-only port 9120 publishing, dedicated rootless cloudflared runtime, and least-privilege Cloudflare edge port 7844 egress). Defaults to false. | `bool` | `false` | no |
| enable\_vcn\_flow\_logs | Opt-in flag to enable OCI VCN Flow Logs on the private subnet (defaults to false to preserve OCI's 10 GB monthly Always Free Logging allowance). | `bool` | `false` | no |
| freeform\_tags | Optional freeform tags applied to all taggable OCI resources provisioned by the module. | `map(string)` | `{}` | no |
| hermes\_image | Explicitly pinned ARM64-compatible Hermes Agent container image reference (explicit version tag or @sha256 digest). | `string` | n/a | yes |
| memory\_in\_gbs | Memory in GB for the Hermes Host (1 to 24 and at least equal to ocpus; defaults to 12). PAYG tenancies receive 18,000 free GB-hours/month (24 GB), whereas Oracle's Always Free documentation states 9,000 GB-hours/month (12 GB) for non-PAYG Always Free accounts. | `number` | `12` | no |
| name\_prefix | Prefix applied to display names and DNS labels of provisioned OCI resources. | `string` | `"hermes"` | no |
| ocpus | Number of Ampere A1 Flex OCPUs for the Hermes Host (1 to 4; defaults to 2). PAYG tenancies receive 3,000 free OCPU-hours/month (4 OCPUs), whereas Oracle's Always Free documentation states 1,500 OCPU-hours/month (2 OCPUs) for non-PAYG Always Free accounts. | `number` | `2` | no |
| region | Optional OCI region identifier (for example, "us-phoenix-1"). When null, the OCI provider resolves the region from ~/.oci/config or environment variables. | `string` | `null` | no |
| tenancy\_ocid | OCID of the OCI tenancy root used for the Instance Principal Dynamic Group and optional $1 monthly OCI Budget. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| availability\_domain | OCI Availability Domain hosting the Hermes Host and Data Volume. |
| bastion\_id | OCID of the OCI Bastion targeting the private subnet. |
| bastion\_managed\_ssh\_command | Ready-to-run OCI CLI command to create an ephemeral OCI Bastion Managed SSH session to the Hermes Host. |
| bastion\_port\_forwarding\_command | Ready-to-run OCI CLI command to create an ephemeral OCI Bastion SSH port-forwarding session to the Hermes gateway port (8642). |
| budget\_id | OCID of the optional $1 monthly OCI Budget targeting the Target Compartment, or null when disabled. |
| cloudflare\_tunnel\_token\_secret\_name | Configured OCI Vault secret name storing the Cloudflare Tunnel Token when Cloudflare Tunnel is enabled, or null when disabled. |
| data\_volume\_backup\_policy\_id | OCID of the custom OCI Volume Backup Policy protecting the Data Volume. |
| data\_volume\_id | OCID of the persistent Data Volume attached to the Hermes Host. |
| dynamic\_group\_name | Name of the Instance Principal Dynamic Group granted read-only Vault access. |
| instance\_id | OCID of the Hermes Host compute instance. |
| instance\_private\_ip | Private IPv4 address of the Hermes Host inside the private subnet. |
| private\_subnet\_id | OCID of the private subnet hosting the Hermes Host. |
| vault\_iam\_policy\_id | OCID of the least-privilege OCI IAM policy granting read-only access to Agent Secrets in the Vault. |
| vault\_id | OCID of the OCI Vault storing Agent Secrets for the Hermes Host. |
| vault\_master\_key\_id | OCID of the software-protected AES-256 master encryption key in OCI Vault. |
| vcn\_flow\_log\_id | OCID of the opt-in OCI Logging VCN Flow Log on the private subnet, or null when disabled. |
| vcn\_id | OCID of the VCN hosting the Hermes Host. |
<!-- END_TF_DOCS -->
