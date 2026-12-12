# ADR-0005: Rootless s6-overlay PID 1 User Namespace and Minimal Capabilities

Status: accepted

## Context and Decision

Upstream `NousResearch/hermes-agent` (`v1.0.0+`) replaced `tini` with `s6-overlay` v3 as PID 1 (`entrypoint-dispatch.sh` → `/init`). Its boot hooks (`stage2-hook.sh`, `015-supervise-perms`, `02-reconcile-profiles`) require the container to start as container UID `0` to initialize `/run/s6-rc`, create and `chown` `/run/hermes-service`, `chown` baked root-owned `/tmp/hermes-runtime` (`0700`), and then drop privileges for all runtime services and CLI shims to the unprivileged `hermes` user (UID `10000`) via `s6-setuidgid`. Running the rootless Podman Quadlet with `UserNS=keep-id:uid=10000,gid=10000` (without `User=0`) and `DropCapability=ALL` breaks container boot because PID 1 starts as UID `10000` with zero capabilities, causing permission failures in `/init`, `/run`, and `/tmp/hermes-runtime`.

The Hermes Host Quadlet therefore runs as an opinionated single runtime posture targeting `v1.0.0+`: it starts container PID 1 as namespace UID `0:0` (`User=0`, `Group=0`) while preserving `UserNS=keep-id:uid=10000,gid=10000`, retains `DropCapability=ALL` and `NoNewPrivileges=true`, and re-adds only the six user-namespace-scoped capabilities required by `s6-overlay` boot, privilege drop, and child signaling (`AddCapability=CHOWN DAC_OVERRIDE FOWNER KILL SETGID SETUID`). Inside the rootless user namespace, container UID `0` maps to an unprivileged host subordinate UID (`100000`), while container UID `10000` (`hermes`) maps 1:1 to the unprivileged host `hermes` user. Once `s6-setuidgid` drops to UID `10000`, Linux clears all effective and permitted capabilities on the running Hermes gateway and per-profile supervised processes.

## Considered Options

- **Rootless `s6-overlay` PID 1 with `User=0`/`Group=0`, `UserNS=keep-id:uid=10000,gid=10000`, `NoNewPrivileges=true`, and minimal 6-capability allowlist (chosen):** Keeps zero host root privileges, preserves upstream's primary `s6-overlay` supervision tree (including multi-profile gateways, `hermes doctor` checks, and `hermes-exec-shim.sh`), leaves the running Hermes gateway at container UID `10000` with zero effective capabilities, isolates PID 1 onto a subordinate host UID, and keeps `/opt/data` on the Data Volume owned by host `hermes:hermes` across boots and Hermes Host replacements without `podman unshare` choreography.
- **Default rootless Podman user namespace without `UserNS=keep-id` (rejected):** Maps container UID `0` to host `hermes` and container UID `10000` to subordinate UID `109999`, which forces `podman unshare chown` on `/opt/data`, conflicts with host `hermes:hermes` ownership alignment on Hermes Host replacement, breaks direct `sudo -u hermes` volume checks, and maps PID 1 directly to the host `hermes` UID instead of isolating it to a subuid.
- **Strict zero-capability non-PID-1 fallback with Podman `--init` / `catatonit` (rejected):** Keeps `DropCapability=ALL` with zero `AddCapability` by forcing upstream's non-PID-1 fallback and overriding `XDG_RUNTIME_DIR`, but permanently disables `s6-overlay` supervision, multi-profile gateway reconciliation, and any future upstream `cont-init.d`/`s6-rc.d` hooks.
- **Broad default Podman capability set without `DropCapability=ALL` (rejected):** Grants unnecessary capabilities (such as `NET_BIND_SERVICE`, `FSETID`, `MKNOD`, `SETFCAP`, `SETPCAP`) that neither `s6-overlay` nor Hermes requires.

## Consequences

- Future contributors inspecting the Quadlet unit must preserve `User=0`/`Group=0` alongside `UserNS=keep-id:uid=10000,gid=10000` and the explicit six-capability allowlist rather than removing them under a mistaken assumption that `User=0` grants host root privileges.
- The Data Volume bind mount remains plain `:Z` (SELinux relabeling only); Podman's `:U` recursive chown flag must **not** be added because `:U` would re-own `/opt/data` to container UID `0` (host subuid `100000`) instead of container UID `10000` (host `hermes`).
- `s6-overlay`'s `/run/s6/container_environment` store lives solely on the container's in-memory `/run` `tmpfs` (never on `/opt/data`), preserving ADR-0003.
- Because `--userns=keep-id` consumes the `hermes` user's subordinate ID range, any future sidecar containers under the same user should use explicit `keep-id` or default rootless mapping rather than `--userns=auto`.
