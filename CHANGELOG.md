# Changelog

## [0.4.0](https://github.com/michxymi/terraform-oci-hermes/compare/v0.3.1...v0.4.0) (2026-12-16)


### Features

* add opt-in Cloudflare Tunnel support for Hermes Webapp and Mobile ([#53](https://github.com/michxymi/terraform-oci-hermes/issues/53)) ([dce75bf](https://github.com/michxymi/terraform-oci-hermes/commit/dce75bfff9b6124a582516a4fae9c258eb0a0e28))

## [0.3.1](https://github.com/michxymi/terraform-oci-hermes/compare/v0.3.0...v0.3.1) (2026-12-16)


### Bug Fixes

* **docs:** auto-sync README version pins and fix Registry links ([#45](https://github.com/michxymi/terraform-oci-hermes/issues/45)) ([9188186](https://github.com/michxymi/terraform-oci-hermes/commit/918818619e56e66ae23c7ae60ac14cafd65e63c3))

## [0.3.0](https://github.com/michxymi/terraform-oci-hermes/compare/v0.2.1...v0.3.0) (2026-12-16)


### Features

* **compute:** make Hermes Host image lifecycle drift-free with optional host_image_id pin ([#43](https://github.com/michxymi/terraform-oci-hermes/issues/43)) ([705fbbf](https://github.com/michxymi/terraform-oci-hermes/commit/705fbbfcfd497931e8a06ca82a64343b95ea953c))

## [0.2.1](https://github.com/michxymi/terraform-oci-hermes/compare/v0.2.0...v0.2.1) (2026-12-15)


### Bug Fixes

* resolve live OCI launch, Bastion egress, and gateway port-forwarding issues ([#35](https://github.com/michxymi/terraform-oci-hermes/issues/35)) ([14f501f](https://github.com/michxymi/terraform-oci-hermes/commit/14f501fe971b7eaef506582953ef71d1b77af264))

## [0.2.0](https://github.com/michxymi/terraform-oci-hermes/compare/v0.1.0...v0.2.0) (2026-12-12)


### Features

* **budget:** add $1 forecast OCI Budget alert rule and reconcile A1 PAYG docs ([#33](https://github.com/michxymi/terraform-oci-hermes/issues/33)) ([77b171f](https://github.com/michxymi/terraform-oci-hermes/commit/77b171f6a449a1b0704fd5e1b7c1ba6044496b7d))
* **quadlet:** configure ShmSize, expose container_pids_limit, and raise TimeoutStartSec ([#28](https://github.com/michxymi/terraform-oci-hermes/issues/28)) ([e5b1673](https://github.com/michxymi/terraform-oci-hermes/commit/e5b1673ee4d149669eab86c63fe6d02bb523a837))


### Bug Fixes

* **quadlet:** configure rootless s6-overlay PID 1 userns and minimal capabilities ([#24](https://github.com/michxymi/terraform-oci-hermes/issues/24)) ([39a3d73](https://github.com/michxymi/terraform-oci-hermes/commit/39a3d735a512da5227f6cd27fd07c56e7b52da1c))
* **secrets:** mask /opt/data/.env, synthesize ephemeral API_SERVER_KEY, and guard Data Volume dotenv files ([#31](https://github.com/michxymi/terraform-oci-hermes/issues/31)) ([a8dc20e](https://github.com/michxymi/terraform-oci-hermes/commit/a8dc20e23f6e7c7a53b9432c38e52cbd6817ccec))

## 0.1.0 (2026-12-09)


### Features

* provision hardened Always Free OCI infrastructure for Hermes Agent ([#17](https://github.com/michxymi/terraform-oci-hermes/issues/17)) ([08045f4](https://github.com/michxymi/terraform-oci-hermes/commit/08045f4978fa9b8d50a827a7fb2fe0362cb0d627))
