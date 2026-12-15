# ADR-0002: Private Network with Free OCI Gateways and Bastion-Only Access

Status: accepted

## Context and Decision

The Hermes Host must have zero public IP addresses and zero publicly exposed ports while still supporting outbound chat gateways (such as Telegram, Discord, and Slack), LLM API calls, and administrative access for the Module Consumer. Unlike AWS and GCP, OCI provides NAT Gateways, Service Gateways, Network Security Groups (NSGs), and the OCI Bastion service at $0 on Pay As You Go accounts.

The module therefore places the Hermes Host in a private subnet behind an OCI NAT Gateway (for outbound internet) and an OCI Service Gateway (for private Oracle Services Network traffic to OCI Vault and OS package repositories), with strict NSG egress limited by default to HTTPS (443), DNS (53), and NTP (123) plus an optional consumer allowlist. Administrative access uses OCI Bastion exclusively (requiring an explicit `bastion_client_cidr_block_allow_list` with no `0.0.0.0/0` default), and the host runs Oracle Linux 9 (ARM64) so OCI Bastion Managed SSH works natively with zero static SSH keys on the instance.

## Considered Options

- **Private subnet + free NAT/Service Gateways + OCI Bastion only on Oracle Linux 9 (chosen):** Eliminates public IP exposure at $0, requires zero third-party SaaS accounts or static SSH keys, and prevents lateral-movement risk from an autonomous agent into personal devices.
- **Public subnet with locked-down NSG (rejected):** Unnecessarily widens the attack surface with a public IP when OCI's NAT Gateway is free.
- **Tailscale mesh VPN for admin access (rejected):** Adds a third-party control plane and auth key secret, and places a prompt-injectable AI agent onto the Module Consumer's personal tailnet where misconfigured ACLs could expose personal laptops or LANs.
- **Ubuntu 24.04 LTS ARM64 (rejected):** OCI Bastion Managed SSH is unsupported on Ubuntu ARM instances, forcing Port Forwarding sessions and static SSH keys on the host.

## Consequences

- Agent Users continue to interact with Hermes normally from phones or desktops via outbound chat gateways (such as Telegram), while administrative shell access and port-forwarding to port 8642 happen from a workstation via ephemeral OCI Bastion sessions.
- Because OCI Bastion's private endpoint VNIC resides in the private subnet and does not support Network Security Groups (NSGs), the managed private subnet attaches a dedicated custom Security List with zero ingress rules, zero internet egress rules, and strictly intra-subnet stateful egress on TCP `22` and TCP `8642` (replacing the VCN default Security List so the Hermes Host NSG remains the sole allowlist for external egress and host ingress).
- The module creates a self-contained VCN and OCI Bastion by default, with optional `existing_vcn_id`, `existing_subnet_id`, and `existing_bastion_id` overrides so Module Consumers who have reached OCI's 2-VCN Always Free limit—or who split their PAYG allowance across two module calls—can share a single network and Bastion cleanly.
- Oracle Linux 9 enables native rootless Podman with systemd Quadlets and enforcing SELinux, removing the need for a root container daemon or third-party container repositories.
