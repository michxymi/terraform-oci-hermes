#!/usr/bin/env bash
# Systemd ExecCondition pre-start helper that fetches active Agent Secrets from
# OCI Vault via Instance Principal into an in-memory tmpfs (0600) env file.
#
# Exit codes (aligned with systemd ExecCondition semantics):
#   0   - Active secrets fetched into tmpfs; proceed to start Hermes container.
#   1   - Day-0 standby (zero active matching secrets); skip start cleanly.
#   255 - Configuration, tmpfs, or OCI Vault API error; fail & trigger retry.
set -euo pipefail
umask 077

CONFIG_FILE="${HERMES_VAULT_SYNC_CONFIG:-/etc/hermes/vault-sync.conf}"
COMPARTMENT_OCID=""
VAULT_OCID=""
VAULT_SECRET_NAMES=""
TMP_FILE=""

log() {
  printf '[hermes-vault-sync] %s\n' "$*" >&2
}

trap 'if [[ -n "${TMP_FILE}" ]]; then rm -f "${TMP_FILE}"; fi' EXIT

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
      *) ;;
    esac
  done <"${CONFIG_FILE}"

  if [[ -z "${COMPARTMENT_OCID}" || -z "${VAULT_OCID}" ]]; then
    log "ERROR: COMPARTMENT_OCID and VAULT_OCID must be set in ${CONFIG_FILE}."
    exit 255
  fi
}

main() {
  load_config

  local runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  local secrets_file="${HERMES_SECRETS_FILE:-${runtime_dir}/hermes/secrets.env}"
  local secrets_dir
  secrets_dir="$(dirname "${secrets_file}")"

  mkdir -p "${secrets_dir}"
  chmod 0700 "${secrets_dir}"

  local fs_type
  fs_type="$(stat -f -c '%T' "${secrets_dir}")"
  if [[ "${fs_type}" != "tmpfs" ]]; then
    log "ERROR: refusing to write Agent Secrets outside tmpfs (${secrets_dir} is on ${fs_type})."
    exit 255
  fi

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
    rm -f "${secrets_file}"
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

    printf '%s=%s\n' "${secret_name}" "${decoded_value}" >>"${TMP_FILE}"
  done

  chmod 0600 "${TMP_FILE}"
  mv -f "${TMP_FILE}" "${secrets_file}"
  TMP_FILE=""

  log "Loaded ${#matched_ids[@]} active Agent Secret(s) from OCI Vault ${VAULT_OCID} into tmpfs (${secrets_file})."
  exit 0
}

main "$@"
