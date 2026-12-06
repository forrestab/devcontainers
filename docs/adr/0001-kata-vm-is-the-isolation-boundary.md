# 0001: The Kata VM is the isolation boundary

Status: accepted (2026-12-06)

## Context

These images exist to run coding agents (Claude Code, Codex) somewhere other
than the host, with a human in the loop. The agents run arbitrary commands, so
whatever separates them from the host is the security boundary. A plain
container shares the host kernel, and so does every escape from it.

## Decision

Every devcontainer runs on Docker with `--runtime=kata`: its own Kata
Containers microVM with its own guest kernel. Kata is registered as an extra
Docker runtime; nothing here depends on it being Docker's default.

To keep that boundary intact:

- Every example `devcontainer.json` keeps `"runArgs": ["--runtime=kata"]`.
  `runArgs` don't carry over from image metadata, so a config that drops it
  quietly falls back to runc.
- No host sockets are mounted into a devcontainer: not the Docker socket, not
  Wayland or X11, not the SSH agent, not D-Bus. They're paths out of the VM.
  (VS Code's automatic Wayland mount must be turned off on the host for the
  same reason, and Unix sockets can't cross virtiofs anyway.)
- Host kernel interfaces (`/sys/fs/cgroup`, `/dev/*`, `/proc/*`) are never
  bind-mounted. When something needs them writable, remount the guest's own
  copies inside the VM instead.

Privilege *inside* the guest is acceptable when a feature needs it, because it
is the guest kernel's, not the host's. It is still kept to the minimum (see
[0002](0002-nested-containers-run-unprivileged-dind.md)): the guest kernel and
the hypervisor's emulated devices are what a VM escape would go through.

## Considered

- **Rootless Podman with plain containers.** The original design. It needed a
  stack of UID-mapping and seccomp workarounds, and the host kernel stayed the
  boundary. Kata 2+ doesn't support Podman, so moving to Kata meant moving to
  Docker.
- **Plain runc.** Shares the host kernel; one kernel bug away from the host.
