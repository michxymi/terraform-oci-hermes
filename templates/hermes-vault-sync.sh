#!/usr/bin/env bash
# Systemd ExecCondition pre-start helper that enforces ADR-0003 on the Data
# Volume and fetches active Agent Secrets from OCI Vault via Instance Principal
# into an in-memory tmpfs (0600) env file alongside a 0-byte (0444) empty.env
# mask for /opt/data/.env.
#
# Exit codes (aligned with systemd ExecCondition semantics):
#   0   - Active secrets fetched into tmpfs; proceed to start Hermes container.
#   1   - Day-0 standby (zero active matching secrets); skip start cleanly.
#   255 - Configuration, tmpfs, Data Volume hygiene, API_SERVER_KEY, or OCI
#         Vault API error; fail & trigger retry.
set -euo pipefail
umask 077

CONFIG_FILE="${HERMES_VAULT_SYNC_CONFIG:-/etc/hermes/vault-sync.conf}"
COMPARTMENT_OCID=""
VAULT_OCID=""
VAULT_SECRET_NAMES=""
DATA_MOUNT_POINT="/opt/data"
TMP_FILE=""
EMPTY_TMP_FILE=""

log() {
  printf '[hermes-vault-sync] %s\n' "$*" >&2
}

trap 'if [[ -n "${TMP_FILE}" ]]; then rm -f "${TMP_FILE}"; fi; if [[ -n "${EMPTY_TMP_FILE}" ]]; then rm -f "${EMPTY_TMP_FILE}"; fi' EXIT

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
      DATA_MOUNT_POINT) DATA_MOUNT_POINT="${value}" ;;
      *) ;;
    esac
  done <"${CONFIG_FILE}"

  if [[ -z "${COMPARTMENT_OCID}" || -z "${VAULT_OCID}" ]]; then
    log "ERROR: COMPARTMENT_OCID and VAULT_OCID must be set in ${CONFIG_FILE}."
    exit 255
  fi
}

inspect_dotenv_dir() {
  local data_dir="$1"
  local allow_unshare_signal="${2:-1}"

  if [[ ! -e "${data_dir}" && ! -L "${data_dir}" ]]; then
    return 0
  fi

  if [[ ! -d "${data_dir}" ]]; then
    log "ERROR: Data Volume path ${data_dir} is not a directory; failing closed."
    return 10
  fi

  local -a unreadable=()
  local -a violations=()
  local -a candidates=()

  if [[ ! -r "${data_dir}" || ! -x "${data_dir}" ]]; then
    unreadable+=("${data_dir}")
  else
    candidates+=("${data_dir}/.env" "${data_dir}/.op.env")
    if [[ -L "${data_dir}/profiles" ]]; then
      violations+=("${data_dir}/profiles (symlink is not permitted on the Data Volume)")
    elif [[ -d "${data_dir}/profiles" ]]; then
      if [[ ! -r "${data_dir}/profiles" || ! -x "${data_dir}/profiles" ]]; then
        unreadable+=("${data_dir}/profiles")
      else
        local had_nullglob=0
        shopt -q nullglob && had_nullglob=1
        shopt -s nullglob
        local profile_dir
        for profile_dir in "${data_dir}/profiles"/*; do
          if [[ -L "${profile_dir}" ]]; then
            violations+=("${profile_dir} (symlink is not permitted under profiles/)")
          elif [[ -d "${profile_dir}" ]]; then
            if [[ ! -r "${profile_dir}" || ! -x "${profile_dir}" ]]; then
              unreadable+=("${profile_dir}")
            else
              candidates+=("${profile_dir}/.env")
            fi
          fi
        done
        if ((! had_nullglob)); then
          shopt -u nullglob
        fi
      fi
    fi
  fi

  local candidate
  for candidate in "${candidates[@]}"; do
    if [[ ! -L "${candidate}" && ! -e "${candidate}" ]]; then
      continue
    fi
    if [[ -L "${candidate}" ]]; then
      violations+=("${candidate} (symlink is not permitted on the Data Volume)")
      continue
    fi
    if [[ ! -f "${candidate}" ]]; then
      violations+=("${candidate} (expected regular file, found non-regular file)")
      continue
    fi
    if [[ ! -r "${candidate}" ]]; then
      unreadable+=("${candidate}")
      continue
    fi
    if [[ ! -s "${candidate}" ]]; then
      continue
    fi

    local -a var_names=()
    local -A seen_vars=()
    local has_non_comment=0
    local raw_line line var_name
    if ! { exec 3<"${candidate}"; } 2>/dev/null; then
      unreadable+=("${candidate}")
      continue
    fi
    while IFS= read -r raw_line <&3 || [[ -n "${raw_line}" ]]; do
      line="${raw_line%$'\r'}"
      if [[ "${line}" =~ ^[[:space:]]*$ || "${line}" =~ ^[[:space:]]*# ]]; then
        continue
      fi
      if [[ "${line}" =~ ^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*= ]]; then
        var_name="${BASH_REMATCH[2]}"
        if [[ -z "${seen_vars[${var_name}]:-}" ]]; then
          seen_vars["${var_name}"]=1
          var_names+=("${var_name}")
        fi
      else
        has_non_comment=1
      fi
    done
    exec 3<&-

    if ((${#var_names[@]} > 0 || has_non_comment)); then
      local -a reported_items=("${var_names[@]}")
      if ((has_non_comment)); then
        reported_items+=("<non-comment-entry>")
      fi
      local joined_items="" item_name
      for item_name in "${reported_items[@]}"; do
        if [[ -n "${joined_items}" ]]; then
          joined_items+=", ${item_name}"
        else
          joined_items="${item_name}"
        fi
      done
      violations+=("${candidate} (variables: ${joined_items})")
    fi
  done

  if ((${#unreadable[@]} > 0 && allow_unshare_signal)); then
    return 2
  fi

  if ((${#unreadable[@]} > 0 || ${#violations[@]} > 0)); then
    log "ERROR: refusing to start Hermes because persisted Data Volume dotenv files failed ADR-0003 hygiene checks:"
    local item
    for item in "${violations[@]}"; do
      log "  - ${item}"
    done
    for item in "${unreadable[@]}"; do
      log "  - ${item} (unreadable; unable to verify zero persisted credentials)"
    done
    log "Remediation: migrate all credentials to OCI Vault, remove or truncate persisted dotenv files on the Data Volume (for example, 'truncate -s 0 ${data_dir}/.env' or 'rm -f ${data_dir}/.op.env'), fix permissions if unreadable, and restart hermes.service."
    return 10
  fi

  return 0
}

guard_data_volume_dotenv() {
  local data_dir="$1"
  local rc=0
  inspect_dotenv_dir "${data_dir}" 1 || rc=$?
  if [[ "${rc}" -eq 0 ]]; then
    return 0
  fi
  if [[ "${rc}" -eq 2 ]]; then
    if [[ "${HERMES_IN_PODMAN_UNSHARE:-0}" != "1" ]] && command -v podman >/dev/null 2>&1; then
      local unshare_rc=0
      HERMES_IN_PODMAN_UNSHARE=1 podman unshare -- bash "${BASH_SOURCE[0]}" --inspect-dotenv "${data_dir}" || unshare_rc=$?
      if [[ "${unshare_rc}" -eq 0 ]]; then
        return 0
      fi
      if [[ "${unshare_rc}" -eq 10 ]]; then
        exit 255
      fi
      log "ERROR: podman unshare fallback failed (exit ${unshare_rc}) while inspecting Data Volume dotenv paths under ${data_dir}."
    fi
    inspect_dotenv_dir "${data_dir}" 0 || true
    exit 255
  fi
  exit 255
}

main() {
  if [[ "${1:-}" == "--inspect-dotenv" ]]; then
    if [[ -z "${2:-}" ]]; then
      log "ERROR: --inspect-dotenv requires a directory path."
      exit 10
    fi
    local inspect_rc=0
    inspect_dotenv_dir "$2" 0 || inspect_rc=$?
    exit "${inspect_rc}"
  fi

  load_config

  local runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  local secrets_file="${HERMES_SECRETS_FILE:-${runtime_dir}/hermes/secrets.env}"
  local secrets_dir
  secrets_dir="$(dirname "${secrets_file}")"
  local empty_env_file="${HERMES_EMPTY_ENV_FILE:-${secrets_dir}/empty.env}"
  local empty_env_dir
  empty_env_dir="$(dirname "${empty_env_file}")"

  mkdir -p "${secrets_dir}" "${empty_env_dir}"
  chmod 0700 "${secrets_dir}"

  local fs_type
  fs_type="$(stat -f -c '%T' "${secrets_dir}")"
  if [[ "${fs_type}" != "tmpfs" ]]; then
    log "ERROR: refusing to write Agent Secrets outside tmpfs (${secrets_dir} is on ${fs_type})."
    exit 255
  fi
  if [[ "${empty_env_dir}" != "${secrets_dir}" ]]; then
    local empty_fs_type
    empty_fs_type="$(stat -f -c '%T' "${empty_env_dir}")"
    if [[ "${empty_fs_type}" != "tmpfs" ]]; then
      log "ERROR: refusing to write empty.env outside tmpfs (${empty_env_dir} is on ${empty_fs_type})."
      exit 255
    fi
  fi

  local data_dir="${HERMES_DATA_DIR:-${DATA_MOUNT_POINT:-/opt/data}}"
  guard_data_volume_dotenv "${data_dir}"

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

  local -a raw_entries=()
  if [[ -n "${list_output//[[:space:]]/}" ]]; then
    if ! mapfile -t raw_entries < <(
      printf '%s\n' "${list_output}" \
        | jq -r '.data // [] | .[] | "\(.id)\t\(."secret-name")"'
    ); then
      log "ERROR: failed to parse OCI Vault secret list response."
      exit 255
    fi
  fi

  local use_allowlist=0
  local -A allowlist=()
  if [[ -n "${VAULT_SECRET_NAMES}" ]]; then
    use_allowlist=1
    local -a allowed_names=()
    IFS=',' read -r -a allowed_names <<<"${VAULT_SECRET_NAMES}"
    local allowed_name
    for allowed_name in "${allowed_names[@]}"; do
      [[ -n "${allowed_name}" ]] && allowlist["${allowed_name}"]=1
    done
  fi

  local -a matched_ids=()
  local -a matched_names=()
  local entry secret_id secret_name
  for entry in "${raw_entries[@]}"; do
    [[ -n "${entry}" ]] || continue
    IFS=$'\t' read -r secret_id secret_name <<<"${entry}"
    [[ -n "${secret_id}" && -n "${secret_name}" ]] || continue

    if ((use_allowlist)) && [[ -z "${allowlist[${secret_name}]:-}" ]]; then
      continue
    fi

    if [[ ! "${secret_name}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
      log "WARN: skipping secret '${secret_name}' because it is not a valid POSIX environment variable name."
      continue
    fi

    matched_ids+=("${secret_id}")
    matched_names+=("${secret_name}")
  done

  if [[ ${#matched_ids[@]} -eq 0 ]]; then
    rm -f "${secrets_file}" "${empty_env_file}"
    log "Day-0 standby: zero active matching Agent Secrets found in OCI Vault ${VAULT_OCID}."
    if ((use_allowlist)); then
      log "Configured secret allowlist: ${VAULT_SECRET_NAMES}"
    fi
    log "Add one or more Agent Secrets out-of-band in OCI Vault, then start Hermes:"
    log "  oci vault secret create-base64 --compartment-id ${COMPARTMENT_OCID} --vault-id ${VAULT_OCID} --key-id <VAULT_MASTER_KEY_OCID> --secret-name <SECRET_NAME> --secret-content-content \"\$(printf '%s' '<SECRET_VALUE>' | base64 -w0)\""
    log "  sudo -u hermes XDG_RUNTIME_DIR=\"/run/user/\$(id -u hermes)\" systemctl --user restart hermes.service"
    exit 1
  fi

  TMP_FILE="$(mktemp "${secrets_dir}/.secrets.env.XXXXXX")"
  chmod 0600 "${TMP_FILE}"

  local idx encoded_content decoded_value
  local has_api_server_key=0
  for idx in "${!matched_ids[@]}"; do
    secret_id="${matched_ids[${idx}]}"
    secret_name="${matched_names[${idx}]}"

    if ! encoded_content="$(
      oci secrets secret-bundle get \
        --secret-id "${secret_id}" \
        --auth instance_principal \
        --query 'data."secret-bundle-content".content' \
        --raw-output
    )"; then
      log "ERROR: failed to fetch secret bundle for '${secret_name}' from OCI Vault ${VAULT_OCID}."
      exit 255
    fi

    if ! decoded_value="$(printf '%s' "${encoded_content}" | base64 --decode)"; then
      log "ERROR: failed to base64-decode secret '${secret_name}' from OCI Vault ${VAULT_OCID}."
      exit 255
    fi

    if [[ "${decoded_value}" == *$'\n'* || "${decoded_value}" == *$'\r'* ]]; then
      log "ERROR: secret '${secret_name}' contains newline characters incompatible with Podman --env-file."
      exit 255
    fi

    if [[ "${secret_name}" == "API_SERVER_KEY" ]]; then
      if [[ ${#decoded_value} -lt 16 ]]; then
        log "ERROR: Vault secret 'API_SERVER_KEY' must be at least 16 characters (got ${#decoded_value}). Update 'API_SERVER_KEY' in OCI Vault with a strong value (for example, 'openssl rand -hex 32') or remove it to use an ephemeral loopback key."
        exit 255
      fi
      has_api_server_key=1
    fi

    printf '%s=%s\n' "${secret_name}" "${decoded_value}" >>"${TMP_FILE}"
  done

  if ((! has_api_server_key)); then
    local ephemeral_key
    if ! ephemeral_key="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')" \
      || [[ ! "${ephemeral_key}" =~ ^[0-9a-f]{64}$ ]]; then
      log "ERROR: failed to generate ephemeral loopback API_SERVER_KEY from /dev/urandom."
      exit 255
    fi
    printf 'API_SERVER_KEY=%s\n' "${ephemeral_key}" >>"${TMP_FILE}"
    log "INFO: API_SERVER_KEY not supplied by OCI Vault; generated an ephemeral loopback API_SERVER_KEY in tmpfs for this service lifecycle. Store API_SERVER_KEY (>= 16 characters) in OCI Vault if you need a stable key across restarts."
  fi

  EMPTY_TMP_FILE="$(mktemp "${empty_env_dir}/.empty.env.XXXXXX")"
  chmod 0444 "${EMPTY_TMP_FILE}"
  mv -f "${EMPTY_TMP_FILE}" "${empty_env_file}"
  EMPTY_TMP_FILE=""

  chmod 0600 "${TMP_FILE}"
  mv -f "${TMP_FILE}" "${secrets_file}"
  TMP_FILE=""

  log "Loaded ${#matched_ids[@]} active Agent Secret(s) from OCI Vault ${VAULT_OCID} into tmpfs (${secrets_file})."
  exit 0
}

main "$@"
