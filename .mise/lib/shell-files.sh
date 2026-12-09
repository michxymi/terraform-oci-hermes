#!/usr/bin/env bash
# Shared shell script discovery and shfmt configuration (sourced by .mise/tasks/{fmt,lint}/shell*).

# shellcheck disable=SC2034
SHFMT_ARGS=(-i 2 -ci -bn)

discover_shell_files() {
  local -a candidates=()
  if [[ $# -gt 0 ]]; then
    mapfile -t candidates < <(shfmt -f "$@")
  else
    mapfile -t candidates < <(shfmt -f .)
  fi

  local file
  for file in "${candidates[@]}"; do
    [[ -n "${file}" ]] || continue
    [[ "${file}" == .terraform/* || "${file}" == */.terraform/* ]] && continue
    if git rev-parse --is-inside-work-tree >/dev/null 2>&1 && git check-ignore -q "${file}" 2>/dev/null; then
      continue
    fi
    printf '%s\n' "${file}"
  done
}
