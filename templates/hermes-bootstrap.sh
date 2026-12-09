#!/usr/bin/env bash
# Hardened Oracle Linux 9 (ARM64) bootstrap script for the Hermes Host.
# Configures enforcing SELinux, firewalld, dnf-automatic, bounded journald,
# conditional Data Volume formatting/mounting, the dedicated unprivileged hermes
# user, and rootless Podman systemd Quadlet lingering.
set -euo pipefail

CONFIG_FILE="${HERMES_BOOTSTRAP_CONFIG:-/etc/hermes/bootstrap.conf}"

log() {
  printf '[hermes-bootstrap] %s\n' "$*" >&2
}

load_config() {
  if [[ ! -r "${CONFIG_FILE}" ]]; then
    log "ERROR: configuration file not found or unreadable: ${CONFIG_FILE}"
    exit 1
  fi

  local line key value
  while IFS= read -r line || [[ -n "${line}" ]]; do
    [[ -z "${line}" || "${line}" == \#* ]] && continue
    key="${line%%=*}"
    value="${line#*=}"
    case "${key}" in
      PRIVATE_SUBNET_CIDR) PRIVATE_SUBNET_CIDR="${value}" ;;
      HERMES_GATEWAY_PORT) HERMES_GATEWAY_PORT="${value}" ;;
      DATA_VOLUME_DEVICE) DATA_VOLUME_DEVICE="${value}" ;;
      DATA_MOUNT_POINT) DATA_MOUNT_POINT="${value}" ;;
      *) ;;
    esac
  done <"${CONFIG_FILE}"

  : "${PRIVATE_SUBNET_CIDR:?PRIVATE_SUBNET_CIDR must be set in ${CONFIG_FILE}}"
  : "${HERMES_GATEWAY_PORT:?HERMES_GATEWAY_PORT must be set in ${CONFIG_FILE}}"
  : "${DATA_VOLUME_DEVICE:?DATA_VOLUME_DEVICE must be set in ${CONFIG_FILE}}"
  : "${DATA_MOUNT_POINT:?DATA_MOUNT_POINT must be set in ${CONFIG_FILE}}"
}

configure_selinux() {
  if [[ -f /etc/selinux/config ]]; then
    if grep -Eq '^SELINUX=' /etc/selinux/config; then
      sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config
    else
      printf 'SELINUX=enforcing\n' >>/etc/selinux/config
    fi
  else
    printf 'SELINUX=enforcing\nSELINUXTYPE=targeted\n' >/etc/selinux/config
  fi

  if command -v getenforce >/dev/null 2>&1; then
    if [[ "$(getenforce)" != "Enforcing" ]]; then
      setenforce 1
    fi
  fi
}

configure_journald() {
  systemctl restart systemd-journald
}

install_oci_cli() {
  if command -v oci >/dev/null 2>&1; then
    return 0
  fi

  if ! rpm -q oraclelinux-developer-release-el9 >/dev/null 2>&1; then
    dnf -y install oraclelinux-developer-release-el9
  fi

  dnf -y install --enablerepo=ol9_developer python39-oci-cli
}

configure_dnf_automatic() {
  local conf="/etc/dnf/automatic.conf"
  if [[ -f "${conf}" ]]; then
    sed -i \
      -e 's/^upgrade_type[[:space:]]*=.*/upgrade_type = security/' \
      -e 's/^download_updates[[:space:]]*=.*/download_updates = yes/' \
      -e 's/^apply_updates[[:space:]]*=.*/apply_updates = yes/' \
      "${conf}"
  else
    cat >"${conf}" <<'EOF'
[commands]
upgrade_type = security
random_sleep = 300
download_updates = yes
apply_updates = yes
EOF
  fi

  systemctl enable --now dnf-automatic.timer
}

configure_firewalld() {
  systemctl enable --now firewalld

  firewall-cmd --permanent --zone=public --remove-service=ssh >/dev/null 2>&1 || true
  firewall-cmd --permanent --zone=public --remove-service=cockpit >/dev/null 2>&1 || true
  firewall-cmd --permanent --zone=public --remove-service=dhcpv6-client >/dev/null 2>&1 || true
  firewall-cmd --permanent --zone=public --set-target=DROP

  firewall-cmd --permanent --zone=public --add-rich-rule="rule family=\"ipv4\" source address=\"${PRIVATE_SUBNET_CIDR}\" port port=\"22\" protocol=\"tcp\" accept"
  firewall-cmd --permanent --zone=public --add-rich-rule="rule family=\"ipv4\" source address=\"${PRIVATE_SUBNET_CIDR}\" port port=\"${HERMES_GATEWAY_PORT}\" protocol=\"tcp\" accept"
  firewall-cmd --reload
}

ensure_hermes_user() {
  if ! id -u hermes >/dev/null 2>&1; then
    useradd --create-home --home-dir /home/hermes --shell /sbin/nologin --user-group hermes
  fi

  if ! grep -q '^hermes:' /etc/subuid 2>/dev/null; then
    usermod --add-subuids 100000-165535 hermes
  fi

  if ! grep -q '^hermes:' /etc/subgid 2>/dev/null; then
    usermod --add-subgids 100000-165535 hermes
  fi

  chmod 0750 /home/hermes
  chown hermes:hermes /home/hermes
}

wait_for_data_volume() {
  local elapsed=0
  local timeout=180
  while [[ ! -b "${DATA_VOLUME_DEVICE}" ]]; do
    if ((elapsed >= timeout)); then
      log "ERROR: Data Volume device ${DATA_VOLUME_DEVICE} did not appear within ${timeout}s."
      exit 1
    fi
    sleep 2
    elapsed=$((elapsed + 2))
  done
}

mount_data_volume() {
  wait_for_data_volume

  local fs_type
  fs_type="$(blkid -s TYPE -o value "${DATA_VOLUME_DEVICE}" || true)"
  if [[ -z "${fs_type}" ]]; then
    log "Formatting uninitialized Data Volume ${DATA_VOLUME_DEVICE} as ext4."
    mkfs.ext4 -L hermes-data "${DATA_VOLUME_DEVICE}"
    fs_type="ext4"
  else
    log "Preserving existing ${fs_type} filesystem on Data Volume ${DATA_VOLUME_DEVICE}."
  fi

  local volume_uuid
  volume_uuid="$(blkid -s UUID -o value "${DATA_VOLUME_DEVICE}")"
  if [[ -z "${volume_uuid}" ]]; then
    log "ERROR: unable to determine UUID for Data Volume ${DATA_VOLUME_DEVICE}."
    exit 1
  fi

  mkdir -p "${DATA_MOUNT_POINT}"

  local fstab_entry="UUID=${volume_uuid} ${DATA_MOUNT_POINT} ${fs_type} defaults,_netdev,nofail,noatime 0 2"
  if ! grep -Eq "^UUID=${volume_uuid}[[:space:]]+" /etc/fstab; then
    printf '%s\n' "${fstab_entry}" >>/etc/fstab
  fi

  if ! mountpoint -q "${DATA_MOUNT_POINT}"; then
    mount "${DATA_MOUNT_POINT}"
  fi

  chown -R hermes:hermes "${DATA_MOUNT_POINT}"
  chmod 0750 "${DATA_MOUNT_POINT}"
  restorecon -R "${DATA_MOUNT_POINT}" >/dev/null 2>&1 || true
}

configure_quadlet() {
  if [[ -f /etc/hermes/vault-sync.conf ]]; then
    chown root:hermes /etc/hermes/vault-sync.conf
    chmod 0640 /etc/hermes/vault-sync.conf
  fi

  install -d -m 0750 -o hermes -g hermes /home/hermes/.config
  install -d -m 0750 -o hermes -g hermes /home/hermes/.config/containers
  install -d -m 0750 -o hermes -g hermes /home/hermes/.config/containers/systemd
  install -m 0640 -o hermes -g hermes /etc/hermes/hermes.container /home/hermes/.config/containers/systemd/hermes.container

  local hermes_uid
  hermes_uid="$(id -u hermes)"

  loginctl enable-linger hermes
  systemctl start "user@${hermes_uid}.service"

  local runtime_dir="/run/user/${hermes_uid}"
  local bus_socket="${runtime_dir}/bus"
  local elapsed=0
  while [[ ! -S "${bus_socket}" ]]; do
    if ((elapsed >= 30)); then
      log "ERROR: user systemd bus ${bus_socket} did not become ready within 30s."
      exit 1
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done

  runuser -u hermes -- env \
    "XDG_RUNTIME_DIR=${runtime_dir}" \
    "DBUS_SESSION_BUS_ADDRESS=unix:path=${bus_socket}" \
    systemctl --user daemon-reload

  runuser -u hermes -- env \
    "XDG_RUNTIME_DIR=${runtime_dir}" \
    "DBUS_SESSION_BUS_ADDRESS=unix:path=${bus_socket}" \
    systemctl --user start --no-block hermes.service
}

main() {
  load_config
  configure_selinux
  configure_journald
  install_oci_cli
  configure_dnf_automatic
  configure_firewalld
  ensure_hermes_user
  mount_data_volume
  configure_quadlet
  log "Host hardening, Data Volume mount, and rootless Podman Quadlet bootstrap complete."
}

main "$@"
