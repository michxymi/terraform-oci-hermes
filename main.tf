locals {
  # OCI DNS labels allow at most 15 lowercase alphanumeric characters starting with a letter.
  # Reserve 4 characters for suffixes such as "vcn" or "priv".
  dns_label_prefix       = substr(replace(lower(var.name_prefix), "/[^a-z0-9]/", ""), 0, 11)
  hermes_gateway_port    = 8642
  hermes_webapp_port     = 9120
  cloudflare_tunnel_port = 7844
}
