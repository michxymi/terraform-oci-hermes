#!/usr/bin/env bash
# Systemd ExecCondition pre-start helper for the dedicated cloudflared user.
# Fetches only the configured Cloudflare Tunnel Token from OCI Vault via
# Instance Principal into cloudflared's own 0600 tmpfs env file (ADR-0008).
#
# Exit codes (aligned with systemd ExecCondition semantics):
#   0   - Tunnel Token fetched into tmpfs; proceed to start cloudflared.
#   1   - Day-0 standby (no active secret with the configured name); skip start
#         cleanly and log copy-pasteable out-of-band setup instructions.
#   255 - Configuration, tmpfs, empty/multiline token, or OCI Vault API error;
#         fail & trigger retry. The token value is never logged.
set -euo pipefail
umask 077

CONFIG_FILE="${CLOUDFLARED_VAULT_SYNC_CONFIG:-/etc/cloudflared/vault-sync.conf}"
COMPARTMENT_OCID=""
VAULT_OCID=""
TUNNEL_TOKEN_SECRET_NAME=""
TMP_FILE=""

log() {
  printf '[cloudflared-vault-sync] %s\n' "$*" >&2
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
      TUNNEL_TOKEN_SECRET_NAME) TUNNEL_TOKEN_SECRET_NAME="${value}" ;;
      *) ;;
    esac
  done <"${CONFIG_FILE}"

  if [[ -z "${COMPARTMENT_OCID}" || -z "${VAULT_OCID}" || -z "${TUNNEL_TOKEN_SECRET_NAME}" ]]; then
    log "ERROR: COMPARTMENT_OCID, VAULT_OCID, and TUNNEL_TOKEN_SECRET_NAME must be set in ${CONFIG_FILE}."
    exit 255
  fi
}

prepare_runtime_dir() {
  local token_dir="$1"

  if ! mkdir -p "${token_dir}"; then
    log "ERROR: failed to create cloudflared runtime directory ${token_dir}."
    exit 255
  fi
  if ! chmod 0700 "${token_dir}"; then
    log "ERROR: failed to set 0700 permissions on cloudflared runtime directory ${token_dir}."
    exit 255
  fi

  local fs_type
  if ! fs_type="$(stat -f -c '%T' "${token_dir}")"; then
    log "ERROR: failed to determine filesystem type of ${token_dir}."
    exit 255
  fi
  if [[ "${fs_type}" != "tmpfs" ]]; then
    log "ERROR: refusing to write the Cloudflare Tunnel Token outside tmpfs (${token_dir} is on ${fs_type})."
    exit 255
  fi

  local dir_mode
  if ! dir_mode="$(stat -c '%a' "${token_dir}")"; then
    log "ERROR: failed to determine permissions of ${token_dir}."
    exit 255
  fi
  if [[ "${dir_mode}" != "700" ]]; then
    log "ERROR: cloudflared runtime directory ${token_dir} must be mode 0700 (found ${dir_mode})."
    exit 255
  fi
}

main() {
  load_config

  local runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  local token_file="${CLOUDFLARED_TOKEN_FILE:-${runtime_dir}/cloudflared/token.env}"
  local token_dir
  token_dir="$(dirname "${token_file}")"

  prepare_runtime_dir "${token_dir}"

  local list_output
  if ! list_output="$(
    oci vault secret list \
      --compartment-id "${COMPARTMENT_OCID}" \
      --vault-id "${VAULT_OCID}" \
      --lifecycle-state ACTIVE \
      --all \
      --auth instance_principal
  )"; then
    log "ERROR: failed to list active secrets from OCI Vault ${VAULT_OCID} via Instance Principal."
    exit 255
  fi

  local secret_id=""
  if [[ -n "${list_output//[[:space:]]/}" ]]; then
    if ! secret_id="$(
      printf '%s\n' "${list_output}" \
        | jq -r --arg name "${TUNNEL_TOKEN_SECRET_NAME}" '(.data // []) | map(select(."secret-name" == $name)) | (.[0].id // "")'
    )"; then
      log "ERROR: failed to parse OCI Vault secret list response."
      exit 255
    fi
  fi

  if [[ -z "${secret_id}" ]]; then
    if ! rm -f "${token_file}"; then
      log "ERROR: failed to remove stale Cloudflare Tunnel Token file ${token_file} during Day-0 standby."
      exit 255
    fi
    log "Day-0 standby: no active secret named '${TUNNEL_TOKEN_SECRET_NAME}' found in OCI Vault ${VAULT_OCID}."
    log "Create the Tunnel Token out-of-band in OCI Vault, then start cloudflared:"
    log "  oci vault secret create-base64 --compartment-id ${COMPARTMENT_OCID} --vault-id ${VAULT_OCID} --key-id <VAULT_MASTER_KEY_OCID> --secret-name ${TUNNEL_TOKEN_SECRET_NAME} --secret-content-content \"\$(printf '%s' '<TUNNEL_TOKEN>' | base64 -w0)\""
    log "  sudo -u cloudflared XDG_RUNTIME_DIR=\"/run/user/\$(id -u cloudflared)\" systemctl --user start cloudflared.service"
    exit 1
  fi

  local encoded_content
  if ! encoded_content="$(
    oci secrets secret-bundle get \
      --secret-id "${secret_id}" \
      --auth instance_principal \
      --query 'data."secret-bundle-content".content' \
      --raw-output
  )"; then
    log "ERROR: failed to fetch secret bundle for '${TUNNEL_TOKEN_SECRET_NAME}' from OCI Vault ${VAULT_OCID}."
    exit 255
  fi

  local token_value
  if ! token_value="$(printf '%s' "${encoded_content}" | base64 --decode)"; then
    log "ERROR: failed to base64-decode Tunnel Token secret '${TUNNEL_TOKEN_SECRET_NAME}' from OCI Vault ${VAULT_OCID}."
    exit 255
  fi

  if [[ -z "${token_value}" ]]; then
    log "ERROR: Tunnel Token secret '${TUNNEL_TOKEN_SECRET_NAME}' in OCI Vault ${VAULT_OCID} is empty; failing closed."
    exit 255
  fi

  if [[ "${token_value}" == *$'\n'* || "${token_value}" == *$'\r'* ]]; then
    log "ERROR: Tunnel Token secret '${TUNNEL_TOKEN_SECRET_NAME}' contains newline characters incompatible with Podman --env-file."
    exit 255
  fi

  if ! TMP_FILE="$(mktemp "${token_dir}/.token.env.XXXXXX")"; then
    log "ERROR: failed to create temporary Tunnel Token file in ${token_dir}."
    exit 255
  fi
  if ! chmod 0600 "${TMP_FILE}"; then
    log "ERROR: failed to set 0600 permissions on temporary Tunnel Token file ${TMP_FILE}."
    exit 255
  fi
  if ! printf 'TUNNEL_TOKEN=%s\n' "${token_value}" >"${TMP_FILE}"; then
    log "ERROR: failed to write Tunnel Token secret '${TUNNEL_TOKEN_SECRET_NAME}' to temporary file in ${token_dir}."
    exit 255
  fi
  if ! chmod 0600 "${TMP_FILE}"; then
    log "ERROR: failed to set 0600 permissions on temporary Tunnel Token file ${TMP_FILE}."
    exit 255
  fi
  if ! mv -fT "${TMP_FILE}" "${token_file}"; then
    log "ERROR: failed to install Tunnel Token file at ${token_file}."
    exit 255
  fi
  TMP_FILE=""

  local token_mode
  if ! token_mode="$(stat -c '%a' "${token_file}")"; then
    log "ERROR: failed to determine permissions of ${token_file}."
    exit 255
  fi
  if [[ "${token_mode}" != "600" ]]; then
    log "ERROR: Cloudflare Tunnel Token file ${token_file} must be mode 0600 (found ${token_mode})."
    exit 255
  fi

  log "Loaded Tunnel Token secret '${TUNNEL_TOKEN_SECRET_NAME}' from OCI Vault ${VAULT_OCID} into tmpfs (${token_file})."
  exit 0
}

main "$@"
