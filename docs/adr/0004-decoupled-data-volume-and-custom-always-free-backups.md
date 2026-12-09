# ADR-0004: Decoupled Data Volume and Custom Always Free Backup Policy

Status: accepted

## Context and Decision

Hermes accumulates durable state (memory, learned skills, configuration, and session history) inside its `/opt/data` directory. Placing everything on a single boot volume would couple agent state to the OS lifecycle and wipe Hermes whenever the Hermes Host is replaced or upgraded. At the same time, PAYG OCI accounts provide an Always Free allowance of up to 4 OCPUs, 24 GB RAM, 200 GB total block storage, and a tenancy-wide cap of 5 concurrent volume backups—while Oracle's built-in Bronze, Silver, and Gold backup policies retain 12 or more backups and silently incur PAYG charges once the 5-backup cap is exceeded.

The module keeps a clean 1-to-1 boundary (one module call provisions one Hermes Host) and validates compute and storage up to the full PAYG free envelope (`1–4` OCPUs, `1–24` GB RAM, `<= 200` GB combined storage), while defaulting to half the envelope (`2` OCPUs, `12` GB RAM, `50` GB ephemeral Boot Volume + `50` GB persistent Data Volume = `100` GB). Module Consumers can either scale a single Hermes Host up to the full `4/24/200` allowance (for example, 50 GB boot + 150 GB data) or split the allowance cleanly across two workloads or two module calls. Automated backups protect only the Data Volume using a custom OCI Volume Backup Policy configurable up to 4 retained backups and defaulting to 2 retained backups (weekly with 14-day retention), keeping even a split two-host deployment within the tenancy-wide 5-backup cap (`2 x 2 = 4 <= 5`).

## Considered Options

- **Decoupled Boot + Data Volume (default 50+50 GB, validated up to 200 GB total) with custom ≤4-backup policy defaulting to 2 backups (chosen):** Decouples agent state from OS rebuilds, supports both full PAYG (`4/24/200`) and split (`2/12/100 x 2`) topologies cleanly via standard module composition, keeps backups at the OCI control-plane layer where a compromised agent inside the host cannot delete them, and avoids exceeding OCI's 5-backup tenancy cap even when running two hosts.
- **Single 100 GB or 200 GB Boot Volume (rejected):** Simpler provisioning, but instance replacement destroys Hermes state unless manually backed up externally.
- **Multiple Hermes Hosts inside a single module call (rejected):** Concurrent pollers for a single Hermes bot conflict on chat gateways such as Telegram, while independent agents need separate Data Volumes, Vaults, and lifecycles that are cleaner to compose as separate module calls.
- **Oracle-defined Bronze/Silver/Gold backup policy (rejected):** Automatically accumulates more than 5 backups and triggers unexpected PAYG billing.

## Consequences

- The Boot Volume is intentionally not backed up because the OS and runtime are deterministically recreated by Terraform and `cloud-init`.
- Volumes use Oracle-managed AES-256 encryption at rest by default ($0), with an optional `kms_key_id` input for Module Consumers who want Customer-Managed Key encryption without coupling default `terraform destroy` workflows to OCI Vault's 7–30 day key pending-deletion window.
- Terraform variable validations enforce the PAYG Always Free compute, storage, and backup caps at plan time, paired with an optional $1 OCI Budget alert scoped to the Target Compartment.
