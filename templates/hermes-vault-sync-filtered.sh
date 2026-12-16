#!/usr/bin/env bash
# Systemd ExecCondition wrapper for Hermes when Cloudflare Tunnel is enabled
# (ADR-0008). Filters EXCLUDED_SECRET_NAMES out of active OCI Vault secrets
# before delegating to the canonical /usr/local/libexec/hermes/vault-sync.sh
# helper via an ephemeral 0600 tmpfs config so disabled deployments keep
# vault-sync.sh and cloud-init byte-for-byte unchanged.
#
# Exit codes (aligned with systemd ExecCondition semantics):
#   0   - Active non-excluded secrets fetched into tmpfs; proceed to start Hermes.
#   1   - Day-0 standby (zero active non-excluded Agent Secrets); skip start cleanly.
#   255 - Configuration, tmpfs, Data Volume hygiene, API_SERVER_KEY, or OCI
#         Vault API error; fail & trigger retry.
set -euo pipefail
umask 077

CONFIG_FILE="${HERMES_VAULT_SYNC_CONFIG:-/etc/hermes/vault-sync.conf}"
INNER_SYNC="${HERMES_VAULT_SYNC_INNER:-/usr/local/libexec/hermes/vault-sync.sh}"
COMPARTMENT_OCID=""
VAULT_OCID=""
VAULT_SECRET_NAMES=""
EXCLUDED_SECRET_NAMES=""
DATA_MOUNT_POINT="/opt/data"
TMP_CONF=""

readonly RC_HYGIENE_FAILED=10

log() {
  printf '[hermes-vault-sync-filtered] %s\n' "$*" >&2
}

trap 'if [[ -n "${TMP_CONF}" ]]; then rm -f "${TMP_CONF}"; fi' EXIT

load_config() {
  if [[ ! -r "${CONFIG_FILE}" ]]; then
    log "ERROR: configuration file not found or unreadable: ${CONFIG_FILE}"
    exit 255
  fi

  local line key value
  while IFS= read -r line || [[ -n "${line}" ]]; do
    [[ -z "${line}" || "${line}" == \#* ]] && continue
    key="${line%%=*}"
    value="${line#*=}"
    case "${key}" in
      COMPARTMENT_OCID) COMPARTMENT_OCID="${value}" ;;
      VAULT_OCID) VAULT_OCID="${value}" ;;
      VAULT_SECRET_NAMES) VAULT_SECRET_NAMES="${value}" ;;
      EXCLUDED_SECRET_NAMES) EXCLUDED_SECRET_NAMES="${value}" ;;
      DATA_MOUNT_POINT) DATA_MOUNT_POINT="${value}" ;;
      *) ;;
    esac
  done <"${CONFIG_FILE}"

  if [[ -z "${COMPARTMENT_OCID}" || -z "${VAULT_OCID}" ]]; then
    log "ERROR: COMPARTMENT_OCID and VAULT_OCID must be set in ${CONFIG_FILE}."
    exit 255
  fi
}

prepare_runtime_dir() {
  local secrets_dir="$1"

  if ! mkdir -p "${secrets_dir}"; then
    log "ERROR: failed to create secrets directory ${secrets_dir}."
    exit 255
  fi
  if ! chmod 0700 "${secrets_dir}"; then
    log "ERROR: failed to set 0700 permissions on secrets directory ${secrets_dir}."
    exit 255
  fi

  local fs_type
  if ! fs_type="$(stat -f -c '%T' "${secrets_dir}")"; then
    log "ERROR: failed to determine filesystem type of ${secrets_dir}."
    exit 255
  fi
  if [[ "${fs_type}" != "tmpfs" ]]; then
    log "ERROR: refusing to write Agent Secrets outside tmpfs (${secrets_dir} is on ${fs_type})."
    exit 255
  fi

  local dir_mode
  if ! dir_mode="$(stat -c '%a' "${secrets_dir}")"; then
    log "ERROR: failed to determine permissions of ${secrets_dir}."
    exit 255
  fi
  if [[ "${dir_mode}" != "700" ]]; then
    log "ERROR: secrets directory ${secrets_dir} must be mode 0700 (found ${dir_mode})."
    exit 255
  fi
}

guard_dotenv_hygiene() {
  local data_dir="$1"
  local inspect_output=""
  local rc=0

  inspect_output="$("${INNER_SYNC}" --inspect-dotenv "${data_dir}" 2>&1)" || rc=$?
  if [[ "${rc}" -eq 0 ]]; then
    return 0
  fi

  if [[ "${inspect_output}" == *"(unreadable;"* ]] \
    && [[ "${HERMES_IN_PODMAN_UNSHARE:-0}" != "1" ]] \
    && command -v podman >/dev/null 2>&1; then
    local unshare_rc=0
    HERMES_IN_PODMAN_UNSHARE=1 podman unshare -- bash "${INNER_SYNC}" --inspect-dotenv "${data_dir}" || unshare_rc=$?
    if [[ "${unshare_rc}" -eq 0 ]]; then
      return 0
    fi
    if [[ "${unshare_rc}" -eq "${RC_HYGIENE_FAILED}" ]]; then
      exit 255
    fi
    log "ERROR: podman unshare fallback failed (exit ${unshare_rc}) while inspecting Data Volume dotenv paths under ${data_dir}."
  fi

  if [[ -n "${inspect_output}" ]]; then
    printf '%s\n' "${inspect_output}" >&2
  else
    log "ERROR: Data Volume dotenv hygiene check failed for ${data_dir} (exit ${rc})."
  fi
  exit 255
}

enter_day0_standby() {
  local secrets_file="$1"
  local empty_env_file="$2"

  if ! rm -f "${secrets_file}" "${empty_env_file}"; then
    log "ERROR: failed to remove stale tmpfs files (${secrets_file}, ${empty_env_file}) during Day-0 standby."
    exit 255
  fi
  log "Day-0 standby: zero active matching Agent Secrets found in OCI Vault ${VAULT_OCID} (excluding: ${EXCLUDED_SECRET_NAMES})."
  if [[ -n "${VAULT_SECRET_NAMES}" ]]; then
    log "Configured secret allowlist: ${VAULT_SECRET_NAMES}"
  fi
  log "Add one or more Agent Secrets out-of-band in OCI Vault, then start Hermes:"
  log "  oci vault secret create-base64 --compartment-id ${COMPARTMENT_OCID} --vault-id ${VAULT_OCID} --key-id <VAULT_MASTER_KEY_OCID> --secret-name <SECRET_NAME> --secret-content-content \"\$(printf '%s' '<SECRET_VALUE>' | base64 -w0)\""
  log "  sudo -u hermes XDG_RUNTIME_DIR=\"/run/user/\$(id -u hermes)\" systemctl --user restart hermes.service"
  exit 1
}

run_inner_with_allowlist() {
  local secrets_dir="$1"
  local filtered_csv="$2"

  if ! TMP_CONF="$(mktemp "${secrets_dir}/.vault-sync.conf.XXXXXX")"; then
    log "ERROR: failed to create temporary filtered vault-sync config in ${secrets_dir}."
    exit 255
  fi
  if ! chmod 0600 "${TMP_CONF}"; then
    log "ERROR: failed to set 0600 permissions on temporary filtered vault-sync config ${TMP_CONF}."
    exit 255
  fi
  if ! {
    printf 'COMPARTMENT_OCID=%s\n' "${COMPARTMENT_OCID}"
    printf 'VAULT_OCID=%s\n' "${VAULT_OCID}"
    printf 'VAULT_SECRET_NAMES=%s\n' "${filtered_csv}"
    printf 'DATA_MOUNT_POINT=%s\n' "${DATA_MOUNT_POINT}"
  } >"${TMP_CONF}"; then
    log "ERROR: failed to write temporary filtered vault-sync config in ${secrets_dir}."
    exit 255
  fi

  local inner_rc=0
  HERMES_VAULT_SYNC_CONFIG="${TMP_CONF}" "${INNER_SYNC}" || inner_rc=$?
  exit "${inner_rc}"
}

join_csv() {
  local IFS=','
  printf '%s' "$*"
}

main() {
  load_config

  if [[ ! -x "${INNER_SYNC}" ]]; then
    log "ERROR: inner vault sync helper not found or not executable: ${INNER_SYNC}"
    exit 255
  fi

  local -A excluded=()
  if [[ -n "${EXCLUDED_SECRET_NAMES}" ]]; then
    local -a excluded_names=()
    IFS=',' read -r -a excluded_names <<<"${EXCLUDED_SECRET_NAMES}"
    local excluded_name
    for excluded_name in "${excluded_names[@]}"; do
      [[ -n "${excluded_name}" ]] && excluded["${excluded_name}"]=1
    done
  fi

  if [[ ${#excluded[@]} -eq 0 ]]; then
    exec "${INNER_SYNC}" "$@"
  fi

  local runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  local secrets_file="${HERMES_SECRETS_FILE:-${runtime_dir}/hermes/secrets.env}"
  local secrets_dir
  secrets_dir="$(dirname "${secrets_file}")"
  local empty_env_file="${secrets_dir}/empty.env"
  local data_dir="${HERMES_DATA_DIR:-${DATA_MOUNT_POINT:-/opt/data}}"

  prepare_runtime_dir "${secrets_dir}"

  if [[ -n "${VAULT_SECRET_NAMES}" ]]; then
    local -a allowed_names=()
    local -a filtered_allowlist=()
    local -A seen_allowed=()
    IFS=',' read -r -a allowed_names <<<"${VAULT_SECRET_NAMES}"
    local allowed_name
    for allowed_name in "${allowed_names[@]}"; do
      [[ -n "${allowed_name}" ]] || continue
      if [[ -n "${excluded[${allowed_name}]:-}" ]]; then
        continue
      fi
      if [[ -z "${seen_allowed[${allowed_name}]:-}" ]]; then
        seen_allowed["${allowed_name}"]=1
        filtered_allowlist+=("${allowed_name}")
      fi
    done

    if [[ ${#filtered_allowlist[@]} -eq 0 ]]; then
      guard_dotenv_hygiene "${data_dir}"
      enter_day0_standby "${secrets_file}" "${empty_env_file}"
    fi

    run_inner_with_allowlist "${secrets_dir}" "$(join_csv "${filtered_allowlist[@]}")"
  fi

  guard_dotenv_hygiene "${data_dir}"

  local list_output
  if ! list_output="$(
    oci vault secret list \
      --compartment-id "${COMPARTMENT_OCID}" \
      --vault-id "${VAULT_OCID}" \
      --lifecycle-state ACTIVE \
      --all \
      --auth instance_principal
  )"; then
    log "ERROR: failed to list active Agent Secrets from OCI Vault ${VAULT_OCID} via Instance Principal."
    exit 255
  fi

  local parsed_entries=""
  if [[ -n "${list_output//[[:space:]]/}" ]]; then
    if ! parsed_entries="$(
      printf '%s\n' "${list_output}" \
        | jq -r '.data // [] | .[] | "\(.id)\t\(."secret-name")"'
    )"; then
      log "ERROR: failed to parse OCI Vault secret list response."
      exit 255
    fi
  fi

  local -a raw_entries=()
  if [[ -n "${parsed_entries}" ]]; then
    mapfile -t raw_entries <<<"${parsed_entries}"
  fi

  local -a filtered_names=()
  local -A seen_filtered=()
  local entry secret_id secret_name
  for entry in "${raw_entries[@]}"; do
    [[ -n "${entry}" ]] || continue
    IFS=$'\t' read -r secret_id secret_name <<<"${entry}"
    [[ -n "${secret_id}" && -n "${secret_name}" ]] || continue

    if [[ -n "${excluded[${secret_name}]:-}" ]]; then
      continue
    fi

    if [[ ! "${secret_name}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
      log "WARN: skipping secret '${secret_name}' because it is not a valid POSIX environment variable name."
      continue
    fi

    if [[ -z "${seen_filtered[${secret_name}]:-}" ]]; then
      seen_filtered["${secret_name}"]=1
      filtered_names+=("${secret_name}")
    fi
  done

  if [[ ${#filtered_names[@]} -eq 0 ]]; then
    enter_day0_standby "${secrets_file}" "${empty_env_file}"
  fi

  run_inner_with_allowlist "${secrets_dir}" "$(join_csv "${filtered_names[@]}")"
}

main "$@"
