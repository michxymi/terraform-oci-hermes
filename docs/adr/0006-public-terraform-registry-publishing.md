# ADR-0006: Public Terraform Registry Publishing and Version Automation

Status: accepted

## Context and Decision

The module is distributed to Module Consumers through the public Terraform Registry under the coordinates `michxymi/hermes/oci` (`https://registry.terraform.io/modules/michxymi/hermes/oci`). The GitHub repository already follows the Registry's `terraform-<PROVIDER>-<NAME>` naming convention, is public, uses the standard root-module layout, and has a repository description.

Release Please (`release-please-config.json` with `release-type: terraform-module`) remains the single source of truth for releases: merging its release pull request creates a `vX.Y.Z` GitHub tag and GitHub Release from Conventional Commits. The Registry module is registered once through the Registry UI via GitHub OAuth; that one-time publish installs a GitHub webhook on the repository. From then on, every new semantically versioned tag is automatically ingested by the Registry, usually within a minute. No publishing job, Registry API call, or archive upload is added to CI because the public Registry exposes no write API for registering or publishing modules.

The existing `v0.1.0`, `v0.2.0`, and `v0.2.1` tags are published as-is rather than rewritten or deleted. README usage snippets reference the Registry source with a semantic version constraint instead of a Git URL and `ref`.

## Considered Options

- **Release Please tags plus Registry GitHub webhook (chosen):** Reuses the existing automated release pipeline, requires only a one-time manual Registry registration, and lets Module Consumers use the standard Registry source address and version constraints.
- **Custom tag-push or Registry publishing workflow (rejected):** Duplicates Release Please, and the public Registry has no publishing API to call from CI.
- **Forcing a `1.0.0` first release or rewriting existing tags (rejected):** Rewriting already-public tags breaks reproducibility, while the Registry accepts `0.x` semantic versions; future releases can reach `1.0.0` through the normal Conventional Commits flow.
- **Post-release Registry polling workflow (rejected):** The webhook is reliable and the version is verifiable on demand; a polling workflow adds maintenance without preventing publication failures.

## Consequences

- Release Please must continue creating `vX.Y.Z` semantic version tags; tags that do not look like semantic versions are ignored by the Registry.
- Published module versions and tags must not be moved, deleted, or rewritten; cut a new patch, minor, or major release instead.
- The initial Registry registration is a manual, one-time maintainer action; after it is complete, merging a Release Please pull request publishes the new version automatically.
- Maintainers verify a release appeared at `https://registry.terraform.io/modules/michxymi/hermes/oci` (or via `https://registry.terraform.io/v1/modules/michxymi/hermes/oci/versions`) and use the Registry's "Resync Module" action only when a version is missing.
- README usage examples must use the Registry source (`michxymi/hermes/oci`) with a version constraint; local runnable configurations under `examples/` continue referencing the local module path.
