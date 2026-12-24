# 0002: Nested containers run unprivileged dind

Status: accepted (2026-12-06)

## Context

Agents need to run containers (builds, compose stacks, testcontainers) inside
their devcontainer. The usual way, `--privileged` or the devcontainers
`docker-in-docker` feature, has a specific problem under Kata on Docker.

Kata hot-plugs the host's devices into the guest of a privileged container. The
switch that turns this off, `privileged_without_host_devices`, exists only in
containerd's CRI config and in CRI-O. Docker doesn't use CRI and has no
equivalent, and it's not a Kata `configuration.toml` setting. Tested with Kata
4.4 (runtime-rs, QEMU):
`docker run --rm --runtime kata --privileged alpine cat /proc/partitions`
fails in runtime-rs at `handler_devices` → `get_host_path: No such file or
directory`. The runtime walks the host's device list and tries to pass each
device into the VM; it failed only because one path was missing. A different
device layout or a Kata update could let it succeed and hand the guest the
host's raw disks.

## Decision

The `dind` image runs Docker Engine inside the devcontainer's VM with a
minimal, tested set of grants, and **never** `--privileged`:

| Grant | Failure it fixes |
|---|---|
| `--cap-add=SYS_ADMIN`, `--cap-add=NET_ADMIN` | inner dockerd can't mount, manage cgroups, create bridges or set iptables rules |
| `--cap-add=SYS_PTRACE` (added 2026-12-24) | `docker exec` and healthchecks on a nested container running as non-root: `failed to open /proc/<pid>/ns/ipc: Permission denied`. The kernel requires it to open another user's namespaces, even for root |
| `--security-opt=seccomp=unconfined`, `apparmor=unconfined` | inner dockerd's namespace and mount work is blocked. Kata already disables guest seccomp; this keeps working if that default changes |
| `--cgroupns=private` + remount `/sys/fs/cgroup` rw | `can't create directory '/sys/fs/cgroup/init': Read-only file system` (Docker mounts cgroups read-only without `--privileged`) |
| remount `/proc/sys` rw | `failed to set IP forwarding`, `failed to disable IPv6 on container's interface eth0` (per-interface sysctls a single `--sysctl` can't cover) |
| cgroup v2 nesting (move processes into `/sys/fs/cgroup/init`, enable controllers) | dockerd can't delegate controllers from a cgroup that has processes in it |

Inner storage (`/var/lib/docker`) is a tmpfs in guest RAM, sized together with
the VM's `--memory`. A named volume would persist images across restarts, but
volumes reach the guest over virtiofs, and overlayfs can't use virtiofs as its
upper layer: tested, nested runs fail with `failed to mount … overlay …
invalid argument`. fuse-overlayfs would need `--device=/dev/fuse`, a host device
node (against [0001](0001-kata-vm-is-the-isolation-boundary.md)). Lost images on
every stop is the accepted cost.

The remounts and cgroup setup happen in `start-dockerd`, run by
`postStartCommand`. Every one of them touches the guest's own kernel, cgroups
and `/proc`, never the host's. The host's `/sys/fs/cgroup` must never be
bind-mounted to "fix" cgroup errors: under Kata that would share the host's
real cgroup tree.

**Add only what a real failure demands.** If a workload needs more, add the
specific capability, or `--security-opt=systempaths=unconfined` in place of the
`/proc/sys` remount. Not `--cap-add=ALL`: it wouldn't expose host devices
(passthrough comes from `--privileged`'s device list, not from capabilities),
but `SYS_MODULE`, `SYS_RAWIO`, `SYS_TIME` and the rest give a compromised agent
more of the guest kernel and the emulated devices to attack, and that's the
path a VM escape takes.

Docker comes from Docker's apt repo, baked into the image, not from the
`docker-in-docker` devcontainer feature. That feature's metadata sets
`"privileged": true`, which brings `--privileged` back whatever `runArgs` says.

## Considered

- **`--privileged`**: exposes host devices, as above.
- **`--cap-add=ALL --security-opt=systempaths=unconfined`**: works and is a
  reasonable fallback, but grants far more of the guest than dockerd needs.
- **Rootless nested Podman**: the previous design; its workarounds existed only
  because the host kernel was the boundary.
