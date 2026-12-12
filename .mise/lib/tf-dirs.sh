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

tf_readme_path() {
  local dir="$1"
  if [[ "${dir}" == "." ]]; then
    printf 'README.md\n'
  else
    printf '%s/README.md\n' "${dir}"
  fi
}

discover_tf_doc_dirs() {
  local root="${1:-$(tf_repo_root)}"
  shift || true

  local -a dirs=("$@")
  if ((${#dirs[@]} == 0)); then
    mapfile -t dirs < <(discover_tf_dirs "${root}")
  fi

  local dir readme
  for dir in "${dirs[@]}"; do
    [[ -z "${dir}" ]] && continue
    readme="${root}/$(tf_readme_path "${dir}")"
    if [[ -f "${readme}" ]] && grep -Fq '<!-- BEGIN_TF_DOCS -->' "${readme}"; then
      printf '%s\n' "${dir}"
    fi
  done
}

tf_init_no_backend() {
  local dir_path="$1"
  local cache_dir="${TF_PLUGIN_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/terraform/plugin-cache}"
  mkdir -p "${cache_dir}"
  if command -v flock >/dev/null 2>&1; then
    flock "${cache_dir}/.init.lock" \
      env TF_PLUGIN_CACHE_DIR="${cache_dir}" \
      TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true \
      terraform -chdir="${dir_path}" init -backend=false -input=false -no-color >/dev/null
  else
    TF_PLUGIN_CACHE_DIR="${cache_dir}" \
      TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true \
      terraform -chdir="${dir_path}" init -backend=false -input=false -no-color >/dev/null
  fi
}
