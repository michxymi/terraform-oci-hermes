#!/usr/bin/env bash
# Bootstrap for the dedicated unprivileged cloudflared user and its rootless
# Podman Quadlet unit (opt-in Cloudflare Tunnel support, ADR-0008).
# Runs after the Hermes bootstrap so the OCI CLI is already installed.
set -euo pipefail

log() {
  printf '[cloudflared-bootstrap] %s\n' "$*" >&2
}

ensure_cloudflared_user() {
  if ! id -u cloudflared >/dev/null 2>&1; then
    useradd --create-home --home-dir /home/cloudflared --shell /sbin/nologin --user-group cloudflared
  fi

  if ! grep -q '^cloudflared:' /etc/subuid 2>/dev/null; then
    usermod --add-subuids 200000-265535 cloudflared
  fi

  if ! grep -q '^cloudflared:' /etc/subgid 2>/dev/null; then
    usermod --add-subgids 200000-265535 cloudflared
  fi

  chmod 0750 /home/cloudflared
  chown cloudflared:cloudflared /home/cloudflared
}

configure_quadlet() {
  if [[ -f /etc/cloudflared/vault-sync.conf ]]; then
    chown root:cloudflared /etc/cloudflared/vault-sync.conf
    chmod 0640 /etc/cloudflared/vault-sync.conf
  fi

  install -d -m 0750 -o cloudflared -g cloudflared /home/cloudflared/.config
  install -d -m 0750 -o cloudflared -g cloudflared /home/cloudflared/.config/containers
  install -d -m 0750 -o cloudflared -g cloudflared /home/cloudflared/.config/containers/systemd
  install -m 0640 -o cloudflared -g cloudflared /etc/cloudflared/cloudflared.container /home/cloudflared/.config/containers/systemd/cloudflared.container

  local cloudflared_uid
  cloudflared_uid="$(id -u cloudflared)"

  loginctl enable-linger cloudflared
  systemctl start "user@${cloudflared_uid}.service"

  local runtime_dir="/run/user/${cloudflared_uid}"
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

  runuser -u cloudflared -- env \
    "XDG_RUNTIME_DIR=${runtime_dir}" \
    "DBUS_SESSION_BUS_ADDRESS=unix:path=${bus_socket}" \
    systemctl --user daemon-reload

  runuser -u cloudflared -- env \
    "XDG_RUNTIME_DIR=${runtime_dir}" \
    "DBUS_SESSION_BUS_ADDRESS=unix:path=${bus_socket}" \
    systemctl --user start --no-block cloudflared.service
}

main() {
  ensure_cloudflared_user
  configure_quadlet
  log "Dedicated cloudflared user and rootless Podman Quadlet bootstrap complete."
}

main "$@"
