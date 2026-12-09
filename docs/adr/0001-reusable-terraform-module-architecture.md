# ADR-0001: Reusable Terraform Module Architecture

Status: accepted

## Context and Decision

This repository is structured as a public, reusable HashiCorp Terraform module at the repository root rather than a standalone clone-and-apply infrastructure stack. The root module declares only Terraform and provider version constraints (`required_version` and `required_providers`), input variables, managed resources, and outputs. It must not contain `provider` configuration blocks with credentials or `terraform { backend ... }` state blocks. Runnable end-to-end configurations live under `examples/`, and optional internal sub-modules live under `modules/`.

## Considered Options

- **Reusable root module with runnable `examples/` (chosen):** Follows standard Terraform module layout so consumers can reference the repository directly from a `module` block pinned to a semantic version tag, while bringing their own OCI provider authentication and state backend.
- **Standalone clone-and-apply stack (rejected):** Forces every user to fork or copy the repository, couples the code to a single state backend and provider setup, and prevents clean semantic-versioned consumption across environments.

## Consequences

- Contributors must keep the root module free of `provider` blocks, backend blocks, lock files (`.terraform.lock.hcl`), and real variable files (`.tfvars`); runnable setups and sanitized `*.tfvars.example` files belong under `examples/`.
- Local and CI verification commands run Terraform validation with `-backend=false` and automatically discover the root module alongside any subdirectories under `examples/` and `modules/`.
- Automated releases manage semantic version tags from Conventional Commits so module consumers can pin stable versions safely.
