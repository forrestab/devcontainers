# devcontainers

My personal devcontainer images for running coding agents (Claude Code, Codex)
inside a container instead of on the host. Public for convenience. Use them if
they fit, but they're tuned for my setup (Docker + Kata Containers on Linux, amd64).

**The point is isolation:** every devcontainer runs in its own Kata microVM, and
that VM is the boundary between the agents and the host. Nothing here mounts the
host's container socket or any other host socket.

| Image | What's in it |
|---|---|
| `ghcr.io/forrestab/devcontainers/base` | Ubuntu 26.04 devcontainer base, Codex, Claude Code, `gh` |
| `ghcr.io/forrestab/devcontainers/dind` | `base` + Docker Engine (inner daemon), `docker compose`, `docker buildx` |

## Using an image

Copy the example config into your project:

- [`base/devcontainer.json`](base/devcontainer.json)
- [`dind/devcontainer.json`](dind/devcontainer.json)

to `<your-project>/.devcontainer/devcontainer.json`, then "Reopen in Container".
The host needs some one-time setup first: see [Host setup](#host-setup).

**Keep `"runArgs": ["--runtime=kata"]`.** `runArgs` don't carry over from image
metadata, so every project's config needs it, or the container quietly runs on
plain runc and shares the host kernel.

The images don't include Node. A project that needs it adds the
[Node feature](https://github.com/devcontainers/features/tree/main/src/node)
to its config: `"features": { "ghcr.io/devcontainers/features/node:1": {} }`.

Agent config is split three ways:

| What | Where | Shared with |
|---|---|---|
| Logins, settings, plugins, skills | named volumes `claude-shared` / `codex-shared` | every devcontainer, never the host |
| Transcripts (`~/.claude/projects`, `~/.codex/sessions`) | bind mounts, read-write | the host, for history |
| `~/.claude/CLAUDE.md` | bind mount, read-only | the host |

Sign in once inside any container and the login carries over to the others.
The whole host `~/.claude` / `~/.codex` is never mounted: hooks in
`settings.json` and MCP servers in Codex's `config.toml` are commands, and they
would end up running on the host. The trade-off of sharing the volumes: an agent
misbehaving in one container could change hooks or plugins that run in the other
containers, but never on the host.

The workspace is mounted at the **same path** as on the host, so agent session
history lines up with host sessions of the same repo.

### Tags and releases

Images rebuild on changes to `main` and on the 1st of each month. Codex,
Claude Code, `gh` and Docker float to their latest versions on every build.
The OS comes from Microsoft's devcontainer base image, which is pinned by
digest: a monthly Dependabot PR moves it, and merging that PR rebuilds the
images with OS updates. Every build is published as a
[release](https://github.com/forrestab/devcontainers/releases) named by its
build date, listing each image's digest and the Codex, Claude Code and Docker
versions it contains, plus the commits since the previous release.

| Tag | Meaning |
|---|---|
| `latest` | most recent build |
| `YYYY.MM.DD` | the build from that day; a later build the same day is `YYYY.MM.DD-2`, and so on. Never overwritten. |

For an exact image that can't change, pin the digest from the release:
`ghcr.io/forrestab/devcontainers/base@sha256:…`.

The versions are also in each image's labels:

```sh
docker inspect ghcr.io/forrestab/devcontainers/base:latest \
  --format '{{ range $k, $v := .Labels }}{{ $k }}={{ $v }}{{ "\n" }}{{ end }}' | grep dev.versions
```

Each image has a signed build provenance attestation, which proves it was built
by this repo's workflow:

```sh
gh attestation verify oci://ghcr.io/forrestab/devcontainers/base:latest --owner forrestab
```

### Updating agents without a new image

Both CLIs use their native installers and live in `~/.local`, so they can
update themselves in a running container:

- Claude Code auto-updates.
- Codex: `curl -fsSL https://chatgpt.com/codex/install.sh | sh`. Installed
  versions are in `~/.local/share/codex/standalone/releases`.

Updates last until the container is **rebuilt**, which resets to the image's
versions.

## dind

A Docker daemon inside the devcontainer's Kata VM, **without `--privileged`**.
`docker`, `docker compose`, `docker buildx`, testcontainers and other Docker SDKs
talk to that inner daemon. They never reach the host's Docker.

This is not the devcontainers `docker-in-docker` feature. That feature sets
`"privileged": true`, and under Kata on Docker `--privileged` hot-plugs the
host's devices into the VM ([ADR 0002](docs/adr/0002-nested-containers-run-unprivileged-dind.md)).
Don't add it, and don't add `--privileged`.

> [!WARNING]
> **Unsafe without Kata.** These flags with seccomp and AppArmor off under plain
> runc are close to root on the host. Never remove `--runtime=kata`.

The example config adds:

| runArg | Why |
|---|---|
| `--cap-add=SYS_ADMIN`, `--cap-add=NET_ADMIN` | mounts, cgroups, bridges and iptables for the inner dockerd |
| `--cap-add=SYS_PTRACE` | `docker exec`, healthchecks and networking for nested containers that run as non-root |
| `--security-opt=seccomp=unconfined`, `apparmor=unconfined` | namespace and mount work for the inner dockerd |
| `--cgroupns=private` | the guest's own cgroup tree, so it can be remounted read-write |
| `--mount=type=tmpfs,target=/var/lib/docker,tmpfs-size=8g` | inner images and build cache in guest RAM (see below) |
| `--memory=12g` | sizes the whole VM: the tmpfs plus inner containers and builds. Adjust. |

and `postStartCommand: sudo start-dockerd`, which remounts the guest's
`/sys/fs/cgroup` and `/proc/sys` read-write, sets up cgroup v2 nesting, and
starts dockerd. Its log is at `/var/log/dockerd.log`.

**Inner images don't persist.** They live on a tmpfs, so they're gone when the
container stops and they count against the VM's memory. A named volume would
keep them, but volumes reach the VM over virtiofs, and overlayfs can't use
virtiofs as its upper layer (`failed to mount … overlay … invalid argument`).
If you raise `tmpfs-size`, raise `--memory` with it.

Everything granted here applies to the guest VM's kernel, cgroups and `/proc`,
not the host's. Inside the VM, `vscode` has passwordless sudo and is in the
`docker` group, so an agent is effectively root *in the guest*.

Troubleshooting:

- **`can't create directory '/sys/fs/cgroup/init': Read-only file system`:**
  missing `--cgroupns=private`, or `start-dockerd` didn't run.
- **`failed to set IP forwarding`, or `failed to disable IPv6 on container's
  interface`:** `/proc/sys` wasn't remounted. `start-dockerd` didn't run.
- **`failed to open /proc/<pid>/ns/ipc: Permission denied`** from `docker exec`
  or a healthcheck, or `bind-mount /proc/<pid>/ns/net … permission denied` from
  `docker run`: missing `--cap-add=SYS_PTRACE`. Configs copied before it was
  added need the line, then a container rebuild.
- If a workload needs more than this, add the specific capability it fails on
  (or `--security-opt=systempaths=unconfined`), never `--cap-add=ALL` or
  `--privileged`.

## Host setup

The examples need Docker Engine with [Kata Containers](https://katacontainers.io/)
(tested with Kata 4.x, runtime-rs, QEMU) and KVM. Follow Kata's install docs for
your distro, then:

1. Register Kata as a Docker runtime named `kata` in `/etc/docker/daemon.json`
   (merge the `runtimes` key into an existing file) and restart Docker:

   ```json
   { "runtimes": { "kata": { "runtimeType": "io.containerd.kata.v2" } } }
   ```

   `docker info | grep -i runtime` should then list `kata`.

2. Turn off VS Code's Wayland socket mount in your host `settings.json`:

   ```json
   "dev.containers.mountWaylandSocket": false
   ```

   Unix sockets can't cross into the VM, so container start fails without it.
   It's also a hole in the sandbox: the socket reaches your desktop session.

3. After the first start, check from the host that the container really is in a
   VM and not privileged:

   ```sh
   docker inspect -f '{{.HostConfig.Runtime}} {{.HostConfig.Privileged}}' <container>
   # kata false
   ```

The devcontainer CLI matches `vscode`'s UID to your host user, so files the
agents write into the workspace and transcript folders are owned by you.

### Troubleshooting

- **`failed to create shim task … Input/output error (os error 5)`:** a mount the
  VM can't handle, usually the Wayland socket (step 2). Any other host socket
  bind mount does the same.
- **`failed to create shim task … get host path failed … No such file or
  directory`:** the container is `--privileged`, so Kata is trying to pass host
  devices into the VM. Remove it, and check that no devcontainer feature sets
  `"privileged": true`.
- **Container won't start because a bind source doesn't exist:**
  `initializeCommand` didn't create it. A missing file (`CLAUDE.md`) needs
  `touch`, not `mkdir`.
- **Agent CLIs can't write to `~/.claude` or `~/.codex`:** the shared volume was
  created root-owned. Back it up, `docker volume rm claude-shared codex-shared`,
  and restart.
- **`codex: not found`:** `codex-shared` predates the symlink that keeps
  Codex's binaries out of the volume (`~/.codex/packages` →
  `~/.local/share/codex`, see `base/Dockerfile`). Add it once:
  `docker run --rm -v codex-shared:/v ghcr.io/forrestab/devcontainers/base bash -c 'rm -rf /v/packages && ln -s /home/vscode/.local/share/codex /v/packages'`
  (or `docker volume rm codex-shared` and sign in again).
- **Dev server unreachable:** listen on `0.0.0.0`. `--network host` means the
  VM's network, not the host's.

## Developing

- `.devcontainer/` builds `base/` locally, so you can work on this repo in its own image.
- `scripts/test-local.sh` builds both images and starts each one through its
  example `devcontainer.json` (only the image is swapped for the local build), so
  it tests exactly what ships. It checks `kata false` from outside, that no host
  block devices reach the guest, and for dind: nested runs, networking,
  `--hostname`, a private `/proc`, non-root containers, `docker exec`, memory
  limits, builds, compose and healthchecks. Run it on the host; it needs the
  devcontainer CLI (VS Code → "Dev Containers: Install devcontainer CLI").
- CI: [`.github/workflows/build.yml`](.github/workflows/build.yml). Docs and
  `devcontainer.json` changes don't trigger builds.

### Maintenance notes

- **New GHCR packages start private.** After the first push, set each package to
  public under GitHub → Packages → Package settings.
- **GitHub disables scheduled workflows after 60 days without a commit.** Re-enable
  from the Actions tab when GitHub emails about it.

### Future ideas

- Outbound network allowlist (firewall) for agents. Needs `NET_ADMIN` and
  registry access for nested pulls.
- arm64 images.

## License

[MIT](LICENSE)
