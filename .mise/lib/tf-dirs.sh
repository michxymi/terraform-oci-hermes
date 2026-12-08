#!/usr/bin/env bash
# Shared Terraform directory discovery helpers (sourced by .mise/tasks/tf/*).

tf_repo_root() {
  local script_dir
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  (cd "${script_dir}/../.." && pwd)
}

discover_tf_dirs() {
  local root="${1:-$(tf_repo_root)}"
  local -a dirs=()

  if [[ -n "$(find "${root}" -maxdepth 1 -type f -name '*.tf' -print -quit)" ]]; then
    dirs+=(".")
  fi

  local base dir
  for base in examples modules; do
    if [[ -d "${root}/${base}" ]]; then
      while IFS= read -r dir; do
        [[ -n "${dir}" ]] && dirs+=("${dir}")
      done < <(
        cd "${root}" && find "${base}" \
          \( -type d \( -name '.git' -o -name '.terraform' \) -prune \) \
          -o \( -type f -name '*.tf' -print \) \
          | sed 's|/[^/]*$||' \
          | sort -u
      )
    fi
  done

  if ((${#dirs[@]} > 0)); then
    printf '%s\n' "${dirs[@]}"
  fi
}

discover_tf_doc_dirs() {
  local root="${1:-$(tf_repo_root)}"
  local dir readme

  while IFS= read -r dir; do
    [[ -z "${dir}" ]] && continue
    if [[ "${dir}" == "." ]]; then
      readme="${root}/README.md"
    else
      readme="${root}/${dir}/README.md"
    fi
    if [[ -f "${readme}" ]] && grep -Fq '<!-- BEGIN_TF_DOCS -->' "${readme}"; then
      printf '%s\n' "${dir}"
    fi
  done < <(discover_tf_dirs "${root}")
}
