# ADR-0003: Out-of-Band Agent Secrets via Standard OCI Vault, Instance Principal, and tmpfs

Status: accepted

## Context and Decision

Running Hermes requires sensitive Agent Secrets (LLM API keys and messaging gateway tokens). Accepting secret values as Terraform variables would persist plaintext credentials into `terraform.tfstate` and `cloud-init` user-data, while writing them into `/opt/data/.env` would persist them on disk and copy them into block volume backups.

The module therefore provisions a dedicated Always Free Standard OCI Vault, a software-protected AES-256 master key, and an Instance Principal Dynamic Group and least-privilege IAM policy scoped solely to reading secrets in that Vault (with opt-out hooks for an existing Vault or compartment-only IAM). Terraform never accepts or stores Agent Secret values. Instead, Module Consumers create and rotate secrets out-of-band in OCI Vault, and a systemd `ExecCondition` pre-start helper on the Hermes Host fetches active secrets over the OCI Service Gateway into an in-memory `tmpfs` (`0600`) environment file on service start (so an empty Day-0 Vault exits cleanly into standby without crash-looping).

## Considered Options

- **Dedicated Standard OCI Vault + out-of-band secret population + `tmpfs` fetch via Instance Principal (chosen):** Keeps zero secret values in Terraform state, boot metadata, persistent disks, or block volume backups, stays within Always Free limits (Standard Vault, software keys, and up to 150 secrets at $0), and allows adding or rotating secrets without re-running Terraform.
- **Terraform-managed secret values via variables (rejected):** Exposes plaintext credentials in `terraform.tfstate` and plan logs.
- **One-time `cloud-init` write to `/opt/data/.env` (rejected):** Writes plaintext credentials onto the persistent Data Volume and into automated volume backups, and requires manual host edits on rotation.

## Consequences

- On initial Day-0 boot before the Module Consumer populates any Agent Secrets in Vault, the Hermes service exits cleanly into a standby state rather than crash-looping; on subsequent host rebuilds with a populated Vault and existing Data Volume, Hermes starts automatically.
- Because OCI Dynamic Groups are tenancy-level resources, default creation requires `tenancy_ocid` and root/domain IAM permissions; Module Consumers with compartment-only credentials can disable Dynamic Group creation and bind an existing group.
- When a Module Consumer opts into a shared `existing_vault_id`, an explicit `vault_secret_names` allowlist is required so the Hermes Host cannot read unrelated secrets from the shared Vault.
