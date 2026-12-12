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
    error_message = "Hermes Host instance metadata must include base64-encoded cloud-init user_data."
  }

  assert {
    condition     = startswith(base64decode(oci_core_instance.hermes.metadata["user_data"]), "#cloud-config\n")
    error_message = "Decoded cloud-init user_data must begin with the #cloud-config header."
  }

  assert {
    condition     = can(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])))
    error_message = "Decoded cloud-init user_data must parse as valid YAML."
  }
}

run "host_os_hardening_and_bounded_journald" {
  command = apply

  assert {
    condition = (
      yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).package_update == true &&
      contains(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).packages, "container-tools") &&
      contains(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).packages, "oraclelinux-developer-release-el9") &&
      contains(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).packages, "jq") &&
      contains(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).packages, "dnf-automatic") &&
      contains(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).packages, "firewalld") &&
      !contains(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).packages, "python3-oci-cli") &&
      !contains(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).packages, "python39-oci-cli")
    )
    error_message = "cloud-init must install base OL9 packages (container-tools, oraclelinux-developer-release-el9, jq, dnf-automatic, firewalld) without listing python3-oci-cli or python39-oci-cli in the same pre-repo dnf transaction."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/etc/systemd/journald.conf.d/99-hermes.conf" &&
        strcontains(f.content, "SystemMaxUse=") &&
        strcontains(f.content, "MaxRetentionSec=")
      )
    ])
    error_message = "cloud-init must configure bounded local journald retention via /etc/systemd/journald.conf.d/99-hermes.conf."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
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
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/usr/local/libexec/hermes/bootstrap.sh" &&
        f.encoding == "b64" &&
        strcontains(base64decode(f.content), "SELINUX=enforcing") &&
        strcontains(base64decode(f.content), "setenforce 1") &&
        strcontains(base64decode(f.content), "firewall-cmd") &&
        strcontains(base64decode(f.content), "--remove-service=ssh") &&
        strcontains(base64decode(f.content), "--set-target=DROP") &&
        strcontains(base64decode(f.content), "upgrade_type = security") &&
        strcontains(base64decode(f.content), "apply_updates = yes") &&
        strcontains(base64decode(f.content), "dnf-automatic.timer") &&
        strcontains(base64decode(f.content), "oraclelinux-developer-release-el9") &&
        strcontains(base64decode(f.content), "--enablerepo=ol9_developer") &&
        strcontains(base64decode(f.content), "python39-oci-cli")
      )
    ])
    error_message = "Embedded bootstrap script must enforce SELinux, lock down firewalld to the private subnet CIDR, enable dnf-automatic security updates, and install python39-oci-cli from ol9_developer."
  }

  assert {
    condition     = contains(yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).runcmd, "/usr/local/libexec/hermes/bootstrap.sh")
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
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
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
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/usr/local/libexec/hermes/bootstrap.sh" &&
        f.encoding == "b64" &&
        strcontains(base64decode(f.content), "blkid -s TYPE -o value") &&
        strcontains(base64decode(f.content), "mkfs.ext4") &&
        strcontains(base64decode(f.content), "blkid -s UUID -o value") &&
        strcontains(base64decode(f.content), "UUID=") &&
        strcontains(base64decode(f.content), "/etc/fstab") &&
        strcontains(base64decode(f.content), "useradd") &&
        strcontains(base64decode(f.content), "/etc/subuid") &&
        strcontains(base64decode(f.content), "/etc/subgid") &&
        strcontains(base64decode(f.content), "chown -R hermes:hermes")
      )
    ])
    error_message = "Embedded bootstrap script must detect existing filesystems with blkid, format only when unformatted, mount persistently via UUID in /etc/fstab, create the unprivileged hermes user with subuid/subgid, and align /opt/data ownership."
  }
}

run "rootless_podman_quadlet_hardening_and_pinned_image" {
  command = apply

  assert {
    condition = anytrue([
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/etc/hermes/hermes.container" &&
        strcontains(f.content, "Image=docker.io/nousresearch/hermes-agent:v1.0.0") &&
        strcontains(f.content, "ContainerName=hermes") &&
        strcontains(f.content, "Exec=gateway run") &&
        strcontains(f.content, "UserNS=keep-id:uid=10000,gid=10000") &&
        strcontains(f.content, "DropCapability=ALL") &&
        strcontains(f.content, "NoNewPrivileges=true") &&
        strcontains(f.content, "Volume=/opt/data:/opt/data:Z") &&
        strcontains(f.content, "Environment=HERMES_HOME=/opt/data") &&
        strcontains(f.content, "Environment=HERMES_WRITE_SAFE_ROOT=/opt/data") &&
        strcontains(f.content, "EnvironmentFile=%t/hermes/secrets.env") &&
        strcontains(f.content, "PublishPort=8642:8642") &&
        strcontains(f.content, "ShmSize=1024m\n") &&
        strcontains(f.content, "PidsLimit=1024\n") &&
        strcontains(f.content, "PodmanArgs=--memory=9216m\n") &&
        !strcontains(f.content, "--pids-limit") &&
        strcontains(f.content, "ExecCondition=/usr/local/libexec/hermes/vault-sync.sh") &&
        strcontains(f.content, "ExecStopPost=-/usr/bin/rm -f %t/hermes/secrets.env") &&
        strcontains(f.content, "TimeoutStartSec=900\n") &&
        strcontains(f.content, "WantedBy=default.target") &&
        !strcontains(f.content, "podman.sock") &&
        !strcontains(f.content, "docker.sock")
      )
    ])
    error_message = "Rootless Podman Quadlet unit must pin hermes_image, drop all capabilities, enable NoNewPrivileges, apply SELinux :Z bind mount of /opt/data, configure ShmSize, enforce memory and PID limits, set TimeoutStartSec=900, read tmpfs secrets, and mount zero container sockets."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/usr/local/libexec/hermes/bootstrap.sh" &&
        f.encoding == "b64" &&
        strcontains(base64decode(f.content), "/home/hermes/.config/containers/systemd/hermes.container") &&
        strcontains(base64decode(f.content), "loginctl enable-linger hermes") &&
        strcontains(base64decode(f.content), "systemctl --user daemon-reload") &&
        strcontains(base64decode(f.content), "systemctl --user start --no-block hermes.service")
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
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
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
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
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
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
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
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/etc/hermes/hermes.container" &&
        strcontains(f.content, "PidsLimit=2048\n") &&
        !strcontains(f.content, "--pids-limit")
      )
    ])
    error_message = "Quadlet unit must render an overridden container_pids_limit via native PidsLimit= without passing --pids-limit in PodmanArgs."
  }
}

run "quadlet_unit_uses_valid_ol9_directives_only" {
  command = apply

  assert {
    condition = alltrue([
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        alltrue([
          for section_block in split("\n[", trimspace(f.content)) : (
            contains(
              ["Unit", "Container", "Service", "Install"],
              trimprefix(split("]", section_block)[0], "[")
            ) &&
            alltrue([
              for raw_line in slice(split("\n", section_block), 1, length(split("\n", section_block))) : (
                trimspace(raw_line) == "" ||
                startswith(trimspace(raw_line), "#") ||
                (
                  strcontains(raw_line, "=") &&
                  contains(
                    lookup(
                      {
                        Unit = [
                          "After",
                          "Before",
                          "BindsTo",
                          "Description",
                          "Documentation",
                          "PartOf",
                          "Requires",
                          "Wants",
                        ]
                        Container = [
                          "AddCapability",
                          "ContainerName",
                          "DropCapability",
                          "Environment",
                          "EnvironmentFile",
                          "Exec",
                          "Group",
                          "HealthCmd",
                          "HealthInterval",
                          "HealthOnFailure",
                          "HealthRetries",
                          "HealthStartPeriod",
                          "Image",
                          "Network",
                          "NoNewPrivileges",
                          "Notify",
                          "PidsLimit",
                          "PodmanArgs",
                          "PublishPort",
                          "ReadOnly",
                          "ShmSize",
                          "Tmpfs",
                          "User",
                          "UserNS",
                          "Volume",
                        ]
                        Service = [
                          "ExecCondition",
                          "ExecStartPost",
                          "ExecStartPre",
                          "ExecStopPost",
                          "MemoryMax",
                          "Restart",
                          "RestartSec",
                          "TasksMax",
                          "TimeoutStartSec",
                          "TimeoutStopSec",
                        ]
                        Install = [
                          "Alias",
                          "DefaultInstance",
                          "RequiredBy",
                          "WantedBy",
                        ]
                      },
                      trimprefix(split("]", section_block)[0], "["),
                      []
                    ),
                    trimspace(split("=", raw_line)[0])
                  )
                )
              )
            ])
          )
        ])
      ) if f.path == "/etc/hermes/hermes.container"
    ])
    error_message = "Rendered /etc/hermes/hermes.container must use only valid Oracle Linux 9 Podman Quadlet (v4.7+) and systemd section headers and directive keys."
  }
}

run "vault_sync_dedicated_vault_tmpfs_and_day0_standby" {
  command = apply

  assert {
    condition = anytrue([
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/etc/hermes/vault-sync.conf" &&
        strcontains(f.content, "COMPARTMENT_OCID=ocid1.compartment.oc1..mockcompartment\n") &&
        strcontains(f.content, "VAULT_OCID=ocid1.vault.oc1.phx.mockmanaged\n") &&
        strcontains(f.content, "VAULT_SECRET_NAMES=\n")
      )
    ])
    error_message = "Default dedicated Vault mode must configure vault-sync.conf with the Target Compartment, managed Vault OCID, and an empty secret allowlist."
  }

  assert {
    condition = anytrue([
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/usr/local/libexec/hermes/vault-sync.sh" &&
        f.encoding == "b64" &&
        f.permissions == "0755" &&
        strcontains(base64decode(f.content), "oci vault secret list") &&
        strcontains(base64decode(f.content), "--lifecycle-state ACTIVE") &&
        strcontains(base64decode(f.content), "oci secrets secret-bundle get") &&
        strcontains(base64decode(f.content), "--auth instance_principal") &&
        strcontains(base64decode(f.content), "tmpfs") &&
        strcontains(base64decode(f.content), "chmod 0600") &&
        strcontains(base64decode(f.content), "VAULT_SECRET_NAMES") &&
        strcontains(base64decode(f.content), "Day-0 standby") &&
        strcontains(base64decode(f.content), "systemctl --user restart hermes.service") &&
        strcontains(base64decode(f.content), "exit 1") &&
        strcontains(base64decode(f.content), "exit 255")
      )
    ])
    error_message = "Embedded vault-sync.sh must authenticate via Instance Principal, verify tmpfs storage with 0600 permissions, honor secret allowlists, and exit cleanly into Day-0 standby when zero active secrets exist."
  }

  assert {
    condition = (
      !strcontains(base64decode(oci_core_instance.hermes.metadata["user_data"]), "/opt/data/.env") &&
      !strcontains(base64decode(oci_core_instance.hermes.metadata["user_data"]), "OPENAI_API_KEY=") &&
      !strcontains(base64decode(oci_core_instance.hermes.metadata["user_data"]), "ANTHROPIC_API_KEY=") &&
      !strcontains(base64decode(oci_core_instance.hermes.metadata["user_data"]), "TELEGRAM_BOT_TOKEN=")
    )
    error_message = "Rendered cloud-init user_data must never embed plaintext Agent Secret assignments or persist secrets to /opt/data/.env."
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
      for f in yamldecode(base64decode(oci_core_instance.hermes.metadata["user_data"])).write_files : (
        f.path == "/etc/hermes/vault-sync.conf" &&
        strcontains(f.content, "VAULT_OCID=ocid1.vault.oc1.phx.existing\n") &&
        strcontains(f.content, "VAULT_SECRET_NAMES=OPENAI_API_KEY,TELEGRAM_BOT_TOKEN\n")
      )
    ])
    error_message = "Shared Vault mode must configure vault-sync.conf with existing_vault_id and the deduplicated vault_secret_names allowlist."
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
      startswith(base64decode(oci_core_instance.hermes.metadata["user_data"]), "#cloud-config\n")
    )
    error_message = "Supplying an optional ssh_public_key must preserve valid cloud-init user_data alongside ssh_authorized_keys."
  }
}
