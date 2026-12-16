# Agent Instructions

## Agent skills

### Issue tracker

Issues and specs are tracked in GitHub Issues via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Uses the five default canonical triage labels (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context layout (`GLOSSARY.md` and `docs/adr/` at the repo root). See `docs/agents/domain.md`.

## Development workflow

- **Toolchain (`mise`):** All CLI tools are pinned as standalone single binaries in `mise.toml`. Run `mise trust && mise install` before working in a fresh clone or worktree.
- **Worktrees:** Fetch `origin/main` and create new worktrees from `origin/main` so parallel sessions keep the shared checkout untouched.
- **Git hooks (`lefthook`):** Install local git hooks with `lefthook install` so `commit-msg`, `pre-commit`, and `pre-push` checks run automatically.
- **Verification:** Run `mise run check && mise run test` before opening or updating a pull request (use `mise run tf:test -- --dir . -filter=tests/<file>.tftest.hcl` for fast TDD loops); GitHub Actions CI runs both commands.
- **Conventional Commits & signed commits:** Every commit must follow Conventional Commits (validated by `cocogitto` locally and in CI; open scopes are permitted and merge commits are ignored) and be cryptographically signed (`Protect main` enforces verified signatures; `lefthook` checks signatures on `pre-push`).

## Release workflow

- **Automated tags:** Release Please merges create `vX.Y.Z` tags and GitHub Releases on `main`; do not create, move, or delete release tags manually.
- **Public Terraform Registry:** The module `michxymi/hermes/oci` publishes automatically from those tags via its Registry GitHub webhook ([ADR-0006](docs/adr/0006-public-terraform-registry-publishing.md)). Initial registration is a one-time manual step in the Registry UI.
- **Post-release check:** After a release, confirm the version appears at `https://registry.terraform.io/modules/michxymi/hermes/oci` or via `curl -fsS https://registry.terraform.io/v1/modules/michxymi/hermes/oci/versions`; use the Registry's "Resync Module" action only if the version is missing.
