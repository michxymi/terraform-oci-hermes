# terraform-oci-hermes

Reusable HashiCorp Terraform module for provisioning Oracle Cloud Infrastructure (OCI) resources to run the Hermes agent.

See [ADR-0001](docs/adr/0001-reusable-terraform-module-architecture.md) for the reusable module architecture and repository boundary.

## Development

All repository tooling is pinned as standalone single binaries in `mise.toml` via [mise](https://mise.jdx.dev/).

### Setup

```bash
mise trust
mise install
lefthook install
```

### Verification

Run the unified verification suite (the same entrypoint executed by GitHub Actions CI):

```bash
mise run check
```

List all available tasks with:

```bash
mise tasks
```

### Commit Messages

This repository enforces [Conventional Commits](https://www.conventionalcommits.org/) via `cocogitto` (`cog`) in both the local `commit-msg` git hook and CI. Open scopes are allowed (for example, `feat: ...`, `fix: ...`, `docs: ...`, `chore(deps): ...`), and merge commits are ignored.

## Reference

<!-- BEGIN_TF_DOCS -->
<!-- END_TF_DOCS -->
