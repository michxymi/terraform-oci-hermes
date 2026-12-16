# ADR-0007: Drift-Free Host Image Lifecycle and Declarative Pinning

Status: accepted

## Context and Decision

By default, this module resolves the newest available standard Oracle Linux 9 ARM64 platform image via `data.oci_core_images.oracle_linux_9` so Module Consumers do not have to look up region-specific OCI image OCIDs just to get started. However, Oracle periodically publishes updated Oracle Linux 9 platform images; wiring a dynamic lookup directly into `oci_core_instance.hermes.source_details[0].source_id` causes routine `terraform apply` runs (updating the OCI Bastion CIDR allowlist, freeform tags, egress rules, or budget alerts) to unexpectedly plan a Hermes Host replacement. Meanwhile, Module Consumers wanting strict GitOps determinism across environments need an optional way to pin an explicit OCI compute image OCID without confusing it with `hermes_image` (the Hermes Agent container image).

The module therefore separates default host OS stability from explicit host OS pinning using two complementary lifecycle rules on `oci_core_instance.hermes`:

1. **`lifecycle.ignore_changes = [source_details[0].source_id]`:** Ignores upstream Oracle Linux 9 platform image releases on existing Hermes Hosts while leaving sibling `source_details` attributes (`boot_volume_size_in_gbs` and `kms_key_id`) tracked normally. Unattended OS security updates (`dnf-automatic.timer`) continue patching running hosts in place, and intentional Hermes Host replacements—such as bumping `hermes_image` or running `terraform apply -replace`—automatically boot the latest Oracle Linux 9 ARM64 image when `host_image_id` is `null`.
2. **Optional `host_image_id` paired with `terraform_data.hermes_image_pin` and `lifecycle.replace_triggered_by = [terraform_data.hermes_image_pin]`:** Because `ignore_changes` on `source_details[0].source_id` would otherwise silence explicit changes to `var.host_image_id`, the built-in `terraform_data.hermes_image_pin` resource records `input = var.host_image_id` (requiring no extra provider within Terraform `>= 1.9.0`). When `host_image_id` is set, `data.oci_core_images.oracle_linux_9` is skipped (`count = 0`). Any explicit transition (`null → A`, `A → B`, or `A → null`) updates `terraform_data.hermes_image_pin` and declaratively replaces the Hermes Host onto the target image while preserving the decoupled Data Volume (ADR-0004) and OCI Vault Agent Secrets (ADR-0003). Existing deployments upgrading with `host_image_id = null` add `terraform_data.hermes_image_pin` with `input = null` without replacing the running Hermes Host.

The root module also exports `instance_image_id` (`oci_core_instance.hermes.source_details[0].source_id`) so Module Consumers can audit the active host OS image OCID and copy it directly into `host_image_id` when locking down an environment.

## Considered Options

- **`ignore_changes = [source_details[0].source_id]` paired with `terraform_data.hermes_image_pin` + `replace_triggered_by` and optional `host_image_id` (chosen):** Eliminates surprise Hermes Host replacements from upstream Oracle image releases, preserves zero-replacement upgrades for existing unpinned deployments, enables declarative GitOps rollouts across `null → A`, `A → B`, and `A → null` transitions with zero extra providers, skips platform image lookup API calls when pinned, and keeps `boot_volume_size_in_gbs` and `kms_key_id` tracked normally.
- **`ignore_changes = [source_details[0].source_id]` alone without a `terraform_data` pin trigger (rejected):** Prevents upstream image drift, but silently suppresses explicit `host_image_id` changes and forces manual `terraform apply -replace` commands for every OS image rollout.
- **Require every Module Consumer to pass a mandatory `host_image_id` (rejected):** Avoids dynamic lookups entirely, but adds unnecessary onboarding friction because OCI platform image OCIDs differ per region and release.
- **Unconditional dynamic `oci_core_images` lookup without `ignore_changes` (rejected):** Causes unexpected Hermes Host replacement whenever Oracle publishes a newer Oracle Linux 9 image between routine `terraform apply` runs.

## Consequences

- Future contributors must preserve **both** `ignore_changes = [source_details[0].source_id]` and `replace_triggered_by = [terraform_data.hermes_image_pin]` on `oci_core_instance.hermes`; removing `ignore_changes` reintroduces upstream image drift, while removing `replace_triggered_by` breaks declarative `host_image_id` transitions.
- Keep `ignore_changes` scoped strictly to `source_details[0].source_id` (never the whole `source_details` block) so `boot_volume_size_in_gbs` and `kms_key_id` remain managed by Terraform.
- Module Consumers supplying a custom `host_image_id` remain responsible for ensuring it is an ARM64 Oracle Linux 9 image compatible with `VM.Standard.A1.Flex`, the Oracle Cloud Agent Bastion plugin, `dnf-automatic`, `firewalld`, SELinux, and rootless Podman Quadlets (ADR-0002, ADR-0005).
