mock_provider "oci" {
  mock_data "oci_core_services" {
    defaults = {
      services = [
        {
          id          = "ocid1.service.oc1.phx.mockall"
          cidr_block  = "all-phx-services-in-oracle-services-network"
          name        = "All PHX Services In Oracle Services Network"
          description = "All PHX Services In Oracle Services Network"
        }
      ]
    }
  }

  mock_data "oci_core_subnet" {
    defaults = {
      id         = "ocid1.subnet.oc1.phx.existing"
      cidr_block = "10.20.1.0/24"
      vcn_id     = "ocid1.vcn.oc1.phx.existing"
    }
  }

  mock_data "oci_identity_availability_domains" {
    defaults = {
      availability_domains = [
        {
          id             = "ocid1.availabilitydomain.oc1..mockad1"
          name           = "AbCd:US-PHOENIX-1-AD-1"
          compartment_id = "ocid1.compartment.oc1..mockcompartment"
        }
      ]
    }
  }

  mock_data "oci_core_images" {
    defaults = {
      images = [
        {
          id                       = "ocid1.image.oc1.phx.mockol9arm"
          display_name             = "Oracle-Linux-9.5-aarch64-2025.01.01-0"
          operating_system         = "Oracle Linux"
          operating_system_version = "9"
        }
      ]
    }
  }

  mock_resource "oci_core_instance" {
    defaults = {
      id         = "ocid1.instance.oc1.phx.mockhermes"
      private_ip = "10.0.1.10"
    }
  }

  mock_resource "oci_kms_vault" {
    defaults = {
      id                  = "ocid1.vault.oc1.phx.mockmanaged"
      management_endpoint = "https://mockmanaged-management.kms.us-phoenix-1.oraclecloud.com"
    }
  }
}

variables {
  compartment_ocid                     = "ocid1.compartment.oc1..mockcompartment"
  tenancy_ocid                         = "ocid1.tenancy.oc1..mocktenancy"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
}

run "cloud_init_user_data_is_valid_cloud_config" {
  command = apply

  assert {
    condition     = contains(keys(oci_core_instance.hermes.metadata), "user_data")
    error_message = "Hermes Host instance metadata must include base64gzip-encoded cloud-init user_data."
  }

  assert {
    condition     = oci_core_instance.hermes.metadata["user_data"] == base64gzip(local.cloud_init_config)
    error_message = "Hermes Host instance metadata user_data must equal base64gzip(local.cloud_init_config) so cloud-init decompresses it natively under OCI's 32,000-byte metadata limit."
  }

  assert {
    condition     = length(jsonencode(oci_core_instance.hermes.metadata)) <= 32000
    error_message = "Serialized Hermes Host instance metadata must remain strictly within OCI's 32,000-byte LaunchInstance metadata limit."
  }

  assert {
    condition     = startswith(local.cloud_init_config, "#cloud-config\n")
    error_message = "Rendered cloud-init configuration must begin with the #cloud-config header."
  }

  assert {
    condition     = can(yamldecode(local.cloud_init_config))
    error_message = "Rendered cloud-init configuration must parse as valid YAML."
  }
}

run "host_os_hardening_and_bounded_journald" {
  command = apply

  assert {
    condition = (
      yamldecode(local.cloud_init_config).package_update == true &&
      contains(yamldecode(local.cloud_init_config).packages, "container-tools") &&
      contains(yamldecode(local.cloud_init_config).packages, "oraclelinux-developer-release-el9") &&
      contains(yamldecode(local.cloud_init_config).packages, "jq") &&
      contains(yamldecode(local.cloud_init_config).packages, "dnf-automatic") &&
      contains(yamldecode(local.cloud_init_config).packages, "firewalld") &&
      !contains(yamldecode(local.cloud_init_config).packages, "python3-oci-cli") &&
      !contains(yamldecode(local.cloud_init_config).packages, "python39-oci-cli")
    )
    error_message = "cloud-init must install base OL9 packages (container-tools, oraclelinux-developer-release-el9, jq, dnf-automatic, firewalld) without listing python3-oci-cli or python39-oci-cli in the same pre-repo dnf transaction."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/systemd/journald.conf.d/99-hermes.conf" &&
        strcontains(f.content, "SystemMaxUse=") &&
        strcontains(f.content, "MaxRetentionSec=")
      )
    ])
    error_message = "cloud-init must configure bounded local journald retention via /etc/systemd/journald.conf.d/99-hermes.conf."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/bootstrap.conf" &&
        strcontains(f.content, "PRIVATE_SUBNET_CIDR=10.0.1.0/24") &&
        strcontains(f.content, "HERMES_GATEWAY_PORT=8642") &&
        strcontains(f.content, "DATA_VOLUME_DEVICE=/dev/oracleoci/oraclevdb") &&
        strcontains(f.content, "DATA_MOUNT_POINT=/opt/data")
      )
    ])
    error_message = "cloud-init must write /etc/hermes/bootstrap.conf with private subnet CIDR, gateway port 8642, and Data Volume mount settings."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/hermes/bootstrap.sh" &&
        f.content == file("${path.module}/templates/hermes-bootstrap.sh") &&
        strcontains(f.content, "SELINUX=enforcing") &&
        strcontains(f.content, "setenforce 1") &&
        strcontains(f.content, "firewall-cmd") &&
        strcontains(f.content, "--remove-service=ssh") &&
        strcontains(f.content, "--set-target=DROP") &&
        strcontains(f.content, "upgrade_type = security") &&
        strcontains(f.content, "apply_updates = yes") &&
        strcontains(f.content, "dnf-automatic.timer") &&
        strcontains(f.content, "oraclelinux-developer-release-el9") &&
        strcontains(f.content, "--enablerepo=ol9_developer") &&
        strcontains(f.content, "python39-oci-cli")
      )
    ])
    error_message = "Embedded bootstrap script must round-trip cleanly through YAML and enforce SELinux, lock down firewalld to the private subnet CIDR, enable dnf-automatic security updates, and install python39-oci-cli from ol9_developer."
  }

  assert {
    condition     = contains(yamldecode(local.cloud_init_config).runcmd, "/usr/local/libexec/hermes/bootstrap.sh")
    error_message = "cloud-init runcmd must execute /usr/local/libexec/hermes/bootstrap.sh."
  }
}

run "host_os_firewalld_uses_existing_subnet_cidr" {
  command = apply

  variables {
    existing_vcn_id                      = "ocid1.vcn.oc1.phx.existing"
    existing_subnet_id                   = "ocid1.subnet.oc1.phx.existing"
    existing_bastion_id                  = "ocid1.bastion.oc1.phx.existing"
    bastion_client_cidr_block_allow_list = []
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/bootstrap.conf" &&
        strcontains(f.content, "PRIVATE_SUBNET_CIDR=10.20.1.0/24")
      )
    ])
    error_message = "bootstrap.conf must derive PRIVATE_SUBNET_CIDR from existing_subnet_id when reusing an existing private subnet."
  }
}

run "conditional_data_volume_mount_and_unprivileged_user" {
  command = apply

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/hermes/bootstrap.sh" &&
        strcontains(f.content, "blkid -s TYPE -o value") &&
        strcontains(f.content, "mkfs.ext4") &&
        strcontains(f.content, "blkid -s UUID -o value") &&
        strcontains(f.content, "UUID=") &&
        strcontains(f.content, "/etc/fstab") &&
        strcontains(f.content, "useradd") &&
        strcontains(f.content, "/etc/subuid") &&
        strcontains(f.content, "/etc/subgid") &&
        strcontains(f.content, "chown -R hermes:hermes \"$${DATA_MOUNT_POINT}\"")
      )
    ])
    error_message = "Embedded bootstrap script must detect existing filesystems with blkid, format only when unformatted, mount persistently via UUID in /etc/fstab, create the unprivileged hermes user with subuid/subgid, and align /opt/data ownership."
  }
}

run "rootless_podman_quadlet_hardening_and_pinned_image" {
  command = apply

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/hermes.container" &&
        strcontains(f.content, "Image=docker.io/nousresearch/hermes-agent:v1.0.0\n") &&
        strcontains(f.content, "ContainerName=hermes\n") &&
        strcontains(f.content, "Exec=gateway run\n") &&
        strcontains(f.content, "User=0\n") &&
        strcontains(f.content, "Group=0\n") &&
        strcontains(f.content, "UserNS=keep-id:uid=10000,gid=10000\n") &&
        strcontains(f.content, "DropCapability=ALL\n") &&
        strcontains(f.content, "AddCapability=CHOWN DAC_OVERRIDE FOWNER KILL SETGID SETUID\n") &&
        length(regexall("(?m)^AddCapability=", f.content)) == 1 &&
        strcontains(f.content, "NoNewPrivileges=true\n") &&
        strcontains(f.content, "Volume=/opt/data:/opt/data:Z\n") &&
        strcontains(f.content, "Volume=%t/hermes/empty.env:/opt/data/.env:ro,Z\n") &&
        !strcontains(f.content, ":Z,U") &&
        !strcontains(f.content, ":U") &&
        strcontains(f.content, "Environment=HERMES_HOME=/opt/data\n") &&
        strcontains(f.content, "Environment=HERMES_WRITE_SAFE_ROOT=/opt/data\n") &&
        strcontains(f.content, "Environment=API_SERVER_HOST=0.0.0.0\n") &&
        strcontains(f.content, "EnvironmentFile=%t/hermes/secrets.env\n") &&
        strcontains(f.content, "PublishPort=8642:8642\n") &&
        strcontains(f.content, "ShmSize=1024m\n") &&
        strcontains(f.content, "PidsLimit=1024\n") &&
        strcontains(f.content, "PodmanArgs=--memory=9216m\n") &&
        !strcontains(f.content, "--pids-limit") &&
        strcontains(f.content, "ExecCondition=/usr/local/libexec/hermes/vault-sync.sh\n") &&
        strcontains(f.content, "ExecStopPost=-/usr/bin/rm -f %t/hermes/secrets.env %t/hermes/empty.env\n") &&
        strcontains(f.content, "TimeoutStartSec=900\n") &&
        strcontains(f.content, "WantedBy=default.target\n") &&
        !strcontains(f.content, "podman.sock") &&
        !strcontains(f.content, "docker.sock")
      )
    ])
    error_message = "Rootless Podman Quadlet unit must pin hermes_image, run s6-overlay PID 1 as User=0/Group=0 with UserNS=keep-id:uid=10000,gid=10000, drop all capabilities and re-add only CHOWN DAC_OVERRIDE FOWNER KILL SETGID SETUID, enable NoNewPrivileges, apply plain SELinux :Z bind mount of /opt/data without :U, configure ShmSize, enforce memory and PID limits, set TimeoutStartSec=900, read tmpfs secrets, and mount zero container sockets."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/hermes/bootstrap.sh" &&
        strcontains(f.content, "/home/hermes/.config/containers/systemd/hermes.container") &&
        strcontains(f.content, "loginctl enable-linger hermes") &&
        strcontains(f.content, "systemctl --user daemon-reload") &&
        strcontains(f.content, "systemctl --user start --no-block hermes.service")
      )
    ])
    error_message = "Bootstrap script must install the Quadlet unit for the unprivileged hermes user, enable systemd lingering, reload the user daemon, and start hermes.service."
  }
}

run "pinned_digest_image_and_scaled_memory_limit" {
  command = apply

  variables {
    ocpus         = 4
    memory_in_gbs = 24
    hermes_image  = "docker.io/nousresearch/hermes-agent@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/hermes.container" &&
        strcontains(f.content, "Image=docker.io/nousresearch/hermes-agent@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef") &&
        strcontains(f.content, "ShmSize=1024m\n") &&
        strcontains(f.content, "PidsLimit=1024\n") &&
        strcontains(f.content, "PodmanArgs=--memory=18432m\n") &&
        !strcontains(f.content, "--pids-limit")
      )
    ])
    error_message = "Quadlet unit must render @sha256 digest-pinned images, cap ShmSize at 1024m, and scale the container memory limit from memory_in_gbs."
  }
}

run "quadlet_shm_size_scales_on_1gb_host" {
  command = apply

  variables {
    ocpus         = 1
    memory_in_gbs = 1
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/hermes.container" &&
        strcontains(f.content, "ShmSize=256m\n") &&
        strcontains(f.content, "PodmanArgs=--memory=768m\n")
      )
    ])
    error_message = "1 GB Hermes Host must scale ShmSize proportionally to 256m, strictly below the 768m container memory limit."
  }
}

run "quadlet_shm_size_scales_on_2gb_host" {
  command = apply

  variables {
    ocpus         = 1
    memory_in_gbs = 2
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/hermes.container" &&
        strcontains(f.content, "ShmSize=512m\n") &&
        strcontains(f.content, "PodmanArgs=--memory=1536m\n")
      )
    ])
    error_message = "2 GB Hermes Host must scale ShmSize proportionally to 512m, strictly below the 1536m container memory limit."
  }
}

run "quadlet_container_pids_limit_override" {
  command = apply

  variables {
    container_pids_limit = 2048
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/hermes.container" &&
        strcontains(f.content, "PidsLimit=2048\n") &&
        !strcontains(f.content, "--pids-limit")
      )
    ])
    error_message = "Quadlet unit must render an overridden container_pids_limit via native PidsLimit= without passing --pids-limit in PodmanArgs."
  }
}

run "vault_sync_dedicated_vault_tmpfs_and_day0_standby" {
  command = apply

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/vault-sync.conf" &&
        strcontains(f.content, "COMPARTMENT_OCID=ocid1.compartment.oc1..mockcompartment\n") &&
        strcontains(f.content, "VAULT_OCID=ocid1.vault.oc1.phx.mockmanaged\n") &&
        strcontains(f.content, "VAULT_SECRET_NAMES=\n") &&
        strcontains(f.content, "DATA_MOUNT_POINT=/opt/data\n")
      )
    ])
    error_message = "Default dedicated Vault mode must configure vault-sync.conf with the Target Compartment, managed Vault OCID, empty secret allowlist, and Data Volume mount point."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/hermes/vault-sync.sh" &&
        f.permissions == "0755" &&
        f.content == file("${path.module}/templates/hermes-vault-sync.sh") &&
        strcontains(f.content, "oci vault secret list") &&
        strcontains(f.content, "--lifecycle-state ACTIVE") &&
        strcontains(f.content, "oci secrets secret-bundle get") &&
        strcontains(f.content, "--auth instance_principal") &&
        strcontains(f.content, "tmpfs") &&
        strcontains(f.content, "chmod 0600") &&
        strcontains(f.content, "VAULT_SECRET_NAMES") &&
        strcontains(f.content, "Day-0 standby") &&
        strcontains(f.content, "systemctl --user restart hermes.service") &&
        strcontains(f.content, "exit 1") &&
        strcontains(f.content, "exit 255")
      )
    ])
    error_message = "Embedded vault-sync.sh must round-trip cleanly through YAML, authenticate via Instance Principal, verify tmpfs storage with 0600 permissions, honor secret allowlists, and exit cleanly into Day-0 standby when zero active secrets exist."
  }

  assert {
    condition = (
      alltrue([for f in yamldecode(local.cloud_init_config).write_files : f.path != "/opt/data/.env"]) &&
      strcontains(local.hermes_quadlet_unit, "Volume=%t/hermes/empty.env:/opt/data/.env:ro,Z") &&
      !strcontains(replace(local.hermes_quadlet_unit, "Volume=%t/hermes/empty.env:/opt/data/.env:ro,Z", ""), "/opt/data/.env") &&
      !strcontains(local.cloud_init_config, "OPENAI_API_KEY=") &&
      !strcontains(local.cloud_init_config, "ANTHROPIC_API_KEY=") &&
      !strcontains(local.cloud_init_config, "TELEGRAM_BOT_TOKEN=")
    )
    error_message = "Rendered cloud-init configuration must never embed plaintext Agent Secret assignments, must never write /opt/data/.env directly, and must reference /opt/data/.env in the Quadlet unit strictly as the read-only empty tmpfs mask."
  }
}

run "vault_sync_shared_vault_allowlist" {
  command = apply

  variables {
    existing_vault_id  = "ocid1.vault.oc1.phx.existing"
    vault_secret_names = ["OPENAI_API_KEY", "TELEGRAM_BOT_TOKEN", "OPENAI_API_KEY"]
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/vault-sync.conf" &&
        strcontains(f.content, "VAULT_OCID=ocid1.vault.oc1.phx.existing\n") &&
        strcontains(f.content, "VAULT_SECRET_NAMES=OPENAI_API_KEY,TELEGRAM_BOT_TOKEN\n")
      )
    ])
    error_message = "Shared Vault mode must configure vault-sync.conf with existing_vault_id and the deduplicated vault_secret_names allowlist."
  }
}

run "cloudflare_tunnel_enabled_excludes_token_secret_from_vault_sync_config" {
  command = apply

  variables {
    enable_cloudflare_tunnel            = true
    cloudflared_image                   = "docker.io/cloudflare/cloudflared:2025.1.0"
    vault_secret_names                  = ["OPENAI_API_KEY", "TELEGRAM_BOT_TOKEN"]
    cloudflare_tunnel_token_secret_name = "CF_TUNNEL_TOKEN"
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/vault-sync.conf" &&
        f.content == "COMPARTMENT_OCID=ocid1.compartment.oc1..mockcompartment\nVAULT_OCID=ocid1.vault.oc1.phx.mockmanaged\nVAULT_SECRET_NAMES=OPENAI_API_KEY,TELEGRAM_BOT_TOKEN\nDATA_MOUNT_POINT=/opt/data\nEXCLUDED_SECRET_NAMES=CF_TUNNEL_TOKEN\n"
      )
    ])
    error_message = "Enabled Cloudflare Tunnel must append EXCLUDED_SECRET_NAMES with the configured Tunnel Token secret name to the rendered vault-sync.conf."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/hermes/vault-sync-filtered.sh" &&
        f.permissions == "0755" &&
        f.content == file("${path.module}/templates/hermes-vault-sync-filtered.sh") &&
        strcontains(f.content, "EXCLUDED_SECRET_NAMES")
      )
    ])
    error_message = "Enabled Cloudflare Tunnel must embed vault-sync-filtered.sh supporting EXCLUDED_SECRET_NAMES."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/hermes.container" &&
        strcontains(f.content, "ExecCondition=/usr/local/libexec/hermes/vault-sync-filtered.sh\n")
      )
    ])
    error_message = "Enabled Cloudflare Tunnel must point hermes.container ExecCondition to /usr/local/libexec/hermes/vault-sync-filtered.sh."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/hermes/vault-sync.sh" &&
        f.content == file("${path.module}/templates/hermes-vault-sync.sh") &&
        !strcontains(f.content, "EXCLUDED_SECRET_NAMES")
      )
    ])
    error_message = "Canonical vault-sync.sh must remain unchanged without EXCLUDED_SECRET_NAMES so disabled deployments experience zero drift."
  }

  assert {
    condition = (
      can(yamldecode(local.cloud_init_config)) &&
      length(jsonencode(oci_core_instance.hermes.metadata)) <= 32000
    )
    error_message = "Enabled Cloudflare Tunnel cloud-init with excluded secret configuration must remain valid YAML within OCI's 32,000-byte metadata limit."
  }
}

run "cloudflare_tunnel_enabled_unrestricted_vault_still_excludes_token_secret" {
  command = apply

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/etc/hermes/vault-sync.conf" &&
        f.content == "COMPARTMENT_OCID=ocid1.compartment.oc1..mockcompartment\nVAULT_OCID=ocid1.vault.oc1.phx.mockmanaged\nVAULT_SECRET_NAMES=\nDATA_MOUNT_POINT=/opt/data\nEXCLUDED_SECRET_NAMES=CLOUDFLARE_TUNNEL_TOKEN\n"
      )
    ])
    error_message = "Enabled Cloudflare Tunnel with an unrestricted dedicated Vault must still append EXCLUDED_SECRET_NAMES=CLOUDFLARE_TUNNEL_TOKEN to vault-sync.conf."
  }
}

run "cloudflare_tunnel_disabled_keeps_vault_sync_config_baseline" {
  command = apply

  assert {
    condition = (
      local.vault_sync_config == "COMPARTMENT_OCID=ocid1.compartment.oc1..mockcompartment\nVAULT_OCID=ocid1.vault.oc1.phx.mockmanaged\nVAULT_SECRET_NAMES=\nDATA_MOUNT_POINT=/opt/data\n" &&
      !strcontains(local.vault_sync_config, "EXCLUDED_SECRET_NAMES")
    )
    error_message = "Disabled Cloudflare Tunnel must keep rendered vault-sync.conf byte-for-byte identical to the baseline without EXCLUDED_SECRET_NAMES."
  }

  assert {
    condition = (
      anytrue([
        for f in yamldecode(local.cloud_init_config).write_files : (
          f.path == "/usr/local/libexec/hermes/vault-sync.sh" &&
          f.content == file("${path.module}/templates/hermes-vault-sync.sh") &&
          !strcontains(f.content, "EXCLUDED_SECRET_NAMES")
        )
      ]) &&
      alltrue([
        for f in yamldecode(local.cloud_init_config).write_files : f.path != "/usr/local/libexec/hermes/vault-sync-filtered.sh"
      ]) &&
      strcontains(local.hermes_quadlet_unit, "ExecCondition=/usr/local/libexec/hermes/vault-sync.sh\n")
    )
    error_message = "Disabled Cloudflare Tunnel must keep canonical vault-sync.sh untouched, omit vault-sync-filtered.sh, and use vault-sync.sh as hermes.container ExecCondition."
  }
}

run "cloudflare_tunnel_enabled_bootstraps_isolated_cloudflared_user" {
  command = apply

  variables {
    enable_cloudflare_tunnel = true
    cloudflared_image        = "docker.io/cloudflare/cloudflared:2025.1.0"
  }

  assert {
    condition = anytrue([
      for f in yamldecode(local.cloud_init_config).write_files : (
        f.path == "/usr/local/libexec/cloudflared/bootstrap.sh" &&
        strcontains(f.content, "useradd --create-home --home-dir /home/cloudflared --shell /sbin/nologin --user-group cloudflared") &&
        strcontains(f.content, "--add-subuids 200000-265535 cloudflared") &&
        strcontains(f.content, "--add-subgids 200000-265535 cloudflared") &&
        !strcontains(f.content, "100000-165535") &&
        strcontains(f.content, "chmod 0750 /home/cloudflared") &&
        strcontains(f.content, "chown root:cloudflared /etc/cloudflared/vault-sync.conf") &&
        strcontains(f.content, "chmod 0640 /etc/cloudflared/vault-sync.conf") &&
        strcontains(f.content, "/home/cloudflared/.config/containers/systemd/cloudflared.container") &&
        strcontains(f.content, "loginctl enable-linger cloudflared") &&
        strcontains(f.content, "systemctl --user daemon-reload") &&
        strcontains(f.content, "systemctl --user start --no-block cloudflared.service")
      )
    ])
    error_message = "Enabled Cloudflare Tunnel bootstrap must create an unprivileged cloudflared user with its own 200000-265535 subordinate UID/GID range, install its Quadlet unit, enable lingering, and start cloudflared.service."
  }

  assert {
    condition = (
      anytrue([
        for f in yamldecode(local.cloud_init_config).write_files : (
          f.path == "/usr/local/libexec/hermes/bootstrap.sh" &&
          strcontains(f.content, "--add-subuids 100000-165535 hermes")
        )
      ]) &&
      anytrue([
        for f in yamldecode(local.cloud_init_config).write_files : (
          f.path == "/usr/local/libexec/cloudflared/bootstrap.sh" &&
          !strcontains(f.content, "/opt/data") &&
          !strcontains(f.content, "%t/hermes") &&
          !strcontains(f.content, "/run/user/$(id -u hermes)") &&
          strcontains(f.content, "id -u cloudflared")
        )
      ])
    )
    error_message = "Enabled Cloudflare Tunnel must keep the hermes 100000-165535 subordinate range and must not grant cloudflared access to the Data Volume or hermes runtime directory."
  }

  assert {
    condition = (
      length(jsonencode(oci_core_instance.hermes.metadata)) <= 32000 &&
      can(yamldecode(local.cloud_init_config))
    )
    error_message = "Enabled Cloudflare Tunnel bootstrap cloud-init must remain valid YAML within OCI's 32,000-byte metadata limit."
  }
}

run "optional_ssh_key_preserves_cloud_init_user_data" {
  command = apply

  variables {
    ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTesting hermes@test"
  }

  assert {
    condition = (
      oci_core_instance.hermes.metadata["ssh_authorized_keys"] == "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTesting hermes@test" &&
      oci_core_instance.hermes.metadata["user_data"] == base64gzip(local.cloud_init_config) &&
      length(jsonencode(oci_core_instance.hermes.metadata)) <= 32000 &&
      startswith(local.cloud_init_config, "#cloud-config\n")
    )
    error_message = "Supplying an optional ssh_public_key must preserve valid compressed cloud-init user_data alongside ssh_authorized_keys within OCI's 32,000-byte metadata limit."
  }
}
