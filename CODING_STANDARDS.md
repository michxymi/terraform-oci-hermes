# Coding Standards

Judgement-call standards enforced during `/code-review`. Mechanical rules belong in `mise.toml` or `.lefthook/` rather than here.

## Mise tasks and helpers

- **Extract shared logic into `.mise/lib/` (mode `0644`):** When two or more `.mise/tasks/*` scripts share discovery logic, path mapping, or tool flags, move that logic into a non-executable sourced helper under `.mise/lib/` so `mise` does not register it as a runnable task and scripts stay in sync.
- **Avoid redundant discovery passes:** Pass already-discovered file or directory lists into secondary helpers rather than re-traversing the repository in the same task.

## Pre-commit and CI parity

- **Serialize overlapping `pre-commit` mutators:** Under `pre-commit: parallel: true`, group any hook that mutates a file with downstream hooks that mutate or read the same file inside a `piped: true` group (for example, `tf-fmt` → `tf-whitespace` → `tf-docs` → parallel `{tf-validate, tf-lint, tf-security, rumdl}`).
- **Back every `whitespace` exclusion:** Every glob excluded from the catch-all `whitespace` hook in `.lefthook/linters.yml` must be owned by a dedicated formatter or check that enforces trailing-whitespace and EOF-newline hygiene on that file type, including comments.
- **Keep CI single-pass:** Pass dynamic CI inputs via environment variables (such as `COMMIT_RANGE`) and invoke `mise run check` once rather than running a sub-task explicitly and then re-running it unscoped inside `mise run check`.

## Terraform module structure

- **Preserve the reusable-module boundary:** Follow `docs/adr/0001-reusable-terraform-module-architecture.md` — keep root modules free of provider credentials and remote state backend blocks, and place runnable configurations under `examples/`.
- **Opt-in docs markers:** Include `<!-- BEGIN_TF_DOCS -->` / `<!-- END_TF_DOCS -->` in the root `README.md` and in rich example/sub-module READMEs that should receive generated input/output tables.
- **Keep cross-boundary input contracts aligned:** When Terraform variables feed `outputs.tf`, `templates/*.sh`, or manual smoke checklists in `examples/*/README.md` (such as `vault_secret_names` formats, Bastion TTL bounds, or `podman inspect` JSON field values), keep validation regexes, numeric bounds, rendered defaults, and documented expected CLI/JSON outputs consistent across every layer.
- **Factor repeated optional-resource predicates into `local.create_<feature>`:** When an optional resource group's enablement condition is referenced across two or more resource `count`s or outputs, extract a `local.create_<feature>` boolean (matching `network.tf`, `vault.tf`, and `budget.tf`).
- **Protect pinned zero-drift `cloud-init` baselines:** Any change that alters a pinned disabled-mode `sha256(local.cloud_init_config)` test baseline causes a `metadata.user_data` diff and Hermes Host replacement for upgrading Module Consumers; keep opt-in features out of default-mode scripts or record explicit ADR and breaking-change justification before re-baselining.

## Host shell scripts

- **Guard systemd `ExecCondition` failures to `exit 255`:** In pre-start `ExecCondition` helpers under `set -e`, guard operational commands (filesystem writes, temp-file moves, CLI calls) so failures exit `255` rather than `1`, which systemd silently interprets as a clean Day-0 standby skip instead of a retryable error.
- **Preserve trailing newlines when validating decoded secrets:** Bash command substitution (`$(...)`) strips trailing `\n` bytes before newline checks run; append a sentinel byte inside the substitution and strip it afterward so trailing-newline Vault secrets fail closed (`exit 255`) rather than being silently trimmed.
