locals {
  data_mount_point          = "/opt/data"
  container_memory_limit_mb = floor(var.memory_in_gbs * 1024 * 0.75)
  container_shm_size_mb     = min(1024, floor(var.memory_in_gbs * 256))
  # Bounded cloudflared memory for the smallest 1 GB Hermes Host (64m) and
  # capped at 256m so the tunnel sidecar never starves the Hermes container.
  cloudflared_memory_limit_mb = min(256, floor(var.memory_in_gbs * 64))

  journald_bounds_config = <<-EOT
    [Journal]
    Storage=persistent
    Compress=yes
    SystemMaxUse=256M
    RuntimeMaxUse=64M
    MaxRetentionSec=14day
  EOT

  cloudflare_tunnel_webapp_publish   = var.enable_cloudflare_tunnel ? "\nPublishPort=127.0.0.1:${local.hermes_webapp_port}:${local.hermes_webapp_port}" : ""
  cloudflare_tunnel_excluded_secrets = var.enable_cloudflare_tunnel ? "\nEXCLUDED_SECRET_NAMES=${var.cloudflare_tunnel_token_secret_name}" : ""
  hermes_vault_sync_exec_condition   = var.enable_cloudflare_tunnel ? "/usr/local/libexec/hermes/vault-sync-filtered.sh" : "/usr/local/libexec/hermes/vault-sync.sh"

  cloudflared_vault_sync_config = var.enable_cloudflare_tunnel ? (
    <<-EOT
    COMPARTMENT_OCID=${var.compartment_ocid}
    VAULT_OCID=${local.vault_id}
    TUNNEL_TOKEN_SECRET_NAME=${var.cloudflare_tunnel_token_secret_name}
    EOT
  ) : ""

  bootstrap_config = <<-EOT
    PRIVATE_SUBNET_CIDR=${local.private_subnet_cidr_block}
    HERMES_GATEWAY_PORT=${local.hermes_gateway_port}
    DATA_VOLUME_DEVICE=${local.data_volume_device}
    DATA_MOUNT_POINT=${local.data_mount_point}
  EOT

  vault_sync_config = <<-EOT
    COMPARTMENT_OCID=${var.compartment_ocid}
    VAULT_OCID=${local.vault_id}
    VAULT_SECRET_NAMES=${join(",", distinct(var.vault_secret_names))}
    DATA_MOUNT_POINT=${local.data_mount_point}${local.cloudflare_tunnel_excluded_secrets}
  EOT

  hermes_quadlet_unit = <<-EOT
    [Unit]
    Description=Hermes Agent (rootless Podman container)
    After=network-online.target
    Wants=network-online.target

    [Container]
    Image=${var.hermes_image}
    ContainerName=hermes
    Exec=gateway run
    User=0
    Group=0
    UserNS=keep-id:uid=10000,gid=10000
    DropCapability=ALL
    AddCapability=CHOWN DAC_OVERRIDE FOWNER KILL SETGID SETUID
    NoNewPrivileges=true
    Volume=${local.data_mount_point}:${local.data_mount_point}:Z
    Volume=%t/hermes/empty.env:${local.data_mount_point}/.env:ro,Z
    Environment=HERMES_HOME=${local.data_mount_point}
    Environment=HERMES_WRITE_SAFE_ROOT=${local.data_mount_point}
    Environment=API_SERVER_HOST=0.0.0.0
    EnvironmentFile=%t/hermes/secrets.env
    PublishPort=${local.hermes_gateway_port}:${local.hermes_gateway_port}${local.cloudflare_tunnel_webapp_publish}
    ShmSize=${local.container_shm_size_mb}m
    PidsLimit=${var.container_pids_limit}
    PodmanArgs=--memory=${local.container_memory_limit_mb}m

    [Service]
    ExecCondition=${local.hermes_vault_sync_exec_condition}
    ExecStopPost=-/usr/bin/rm -f %t/hermes/secrets.env %t/hermes/empty.env
    Restart=on-failure
    RestartSec=15s
    TimeoutStartSec=900

    [Install]
    WantedBy=default.target
  EOT

  cloudflared_quadlet_unit = var.enable_cloudflare_tunnel ? (
    <<-EOT
    [Unit]
    Description=Cloudflare Tunnel (rootless Podman container)
    After=network-online.target
    Wants=network-online.target

    [Container]
    Image=${var.cloudflared_image}
    ContainerName=cloudflared
    Exec=tunnel --no-autoupdate --edge-ip-version 4 run
    Network=host
    ReadOnly=true
    Tmpfs=/tmp:rw,noexec,nosuid,size=16m
    Tmpfs=/var/run:rw,noexec,nosuid,size=8m
    DropCapability=ALL
    NoNewPrivileges=true
    PidsLimit=256
    PodmanArgs=--memory=${local.cloudflared_memory_limit_mb}m
    EnvironmentFile=%t/cloudflared/token.env

    [Service]
    ExecCondition=/usr/local/libexec/cloudflared/vault-sync.sh
    ExecStopPost=-/usr/bin/rm -f %t/cloudflared/token.env
    Restart=on-failure
    RestartSec=15s
    TimeoutStartSec=300

    [Install]
    WantedBy=default.target
    EOT
  ) : ""

  cloudflared_write_files = var.enable_cloudflare_tunnel ? [
    {
      path        = "/usr/local/libexec/hermes/vault-sync-filtered.sh"
      permissions = "0755"
      owner       = "root:root"
      content     = file("${path.module}/templates/hermes-vault-sync-filtered.sh")
    },
    {
      path        = "/etc/cloudflared/vault-sync.conf"
      permissions = "0640"
      owner       = "root:root"
      content     = local.cloudflared_vault_sync_config
    },
    {
      path        = "/etc/cloudflared/cloudflared.container"
      permissions = "0644"
      owner       = "root:root"
      content     = local.cloudflared_quadlet_unit
    },
    {
      path        = "/usr/local/libexec/cloudflared/vault-sync.sh"
      permissions = "0755"
      owner       = "root:root"
      content     = file("${path.module}/templates/cloudflared-vault-sync.sh")
    },
    {
      path        = "/usr/local/libexec/cloudflared/bootstrap.sh"
      permissions = "0755"
      owner       = "root:root"
      content     = file("${path.module}/templates/cloudflared-bootstrap.sh")
    },
  ] : []

  cloudflared_runcmd = var.enable_cloudflare_tunnel ? ["/usr/local/libexec/cloudflared/bootstrap.sh"] : []

  cloud_init_config = format(
    "#cloud-config\n%s",
    yamlencode({
      package_update = true
      packages = [
        "container-tools",
        "dnf-automatic",
        "firewalld",
        "jq",
        "oraclelinux-developer-release-el9",
      ]
      write_files = concat([
        {
          path        = "/etc/systemd/journald.conf.d/99-hermes.conf"
          permissions = "0644"
          owner       = "root:root"
          content     = local.journald_bounds_config
        },
        {
          path        = "/etc/hermes/bootstrap.conf"
          permissions = "0644"
          owner       = "root:root"
          content     = local.bootstrap_config
        },
        {
          path        = "/etc/hermes/vault-sync.conf"
          permissions = "0644"
          owner       = "root:root"
          content     = local.vault_sync_config
        },
        {
          path        = "/etc/hermes/hermes.container"
          permissions = "0644"
          owner       = "root:root"
          content     = local.hermes_quadlet_unit
        },
        {
          path        = "/usr/local/libexec/hermes/vault-sync.sh"
          permissions = "0755"
          owner       = "root:root"
          content     = file("${path.module}/templates/hermes-vault-sync.sh")
        },
        {
          path        = "/usr/local/libexec/hermes/bootstrap.sh"
          permissions = "0755"
          owner       = "root:root"
          content     = file("${path.module}/templates/hermes-bootstrap.sh")
        },
      ], local.cloudflared_write_files)
      runcmd = concat([
        "/usr/local/libexec/hermes/bootstrap.sh",
      ], local.cloudflared_runcmd)
    })
  )
}
