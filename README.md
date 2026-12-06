# devcontainers

My personal devcontainer images for running coding agents (Claude Code, Codex)
inside a container instead of on the host. Public for convenience. Use them if
they fit, but they're tuned for my setup (Docker + Kata Containers on Linux, amd64).

**The point is isolation:** every devcontainer runs in its own Kata microVM, and
that VM is the boundary between the agents and the host. Nothing here mounts the
host's container socket or any other host socket.

| Image | What's in it |
|---|---|
| `ghcr.io/forrestab/devcontainers/base` | Ubuntu 26.04 devcontainer base, Node 24, Codex, Claude Code, `gh` |
| `ghcr.io/forrestab/devcontainers/podman-nested` | `base` + rootless Podman, `docker` (→ podman), `docker-compose` |

## Using an image

Copy the example config into your project:

- [`base/devcontainer.json`](base/devcontainer.json)
- [`podman-nested/devcontainer.json`](podman-nested/devcontainer.json)

to `<your-project>/.devcontainer/devcontainer.json`, then "Reopen in Container".
The host needs some one-time setup first: see [Host setup](#host-setup).

**Keep `"runArgs": ["--runtime=kata"]`.** `runArgs` don't carry over from image
metadata, so every project's config needs it, or the container quietly runs on
plain runc and shares the host kernel.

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

### Tags

| Tag | Meaning |
|---|---|
| `latest` | most recent build |
| `YYYY-MM-DD` | build from that day (if two builds happen that day, the later wins) |
| `sha-<short>` | built from that commit. Use this for an exact image. |

Images rebuild on changes to `main` and on the 1st of each month. Versions float
(Node 24.x, latest Codex/Claude Code, OS updates). Each image records what it
contains in its labels:

```sh
docker inspect ghcr.io/forrestab/devcontainers/base:latest \
  --format '{{ range $k, $v := .Labels }}{{ $k }}={{ $v }}{{ "\n" }}{{ end }}' | grep dev.versions
```

### Updating agents without a new image

Both CLIs live in `~/.local` and can update themselves in a running container:

- Claude Code auto-updates (native installer).
- Codex: `npm i -g @openai/codex`

Updates last until the container is **rebuilt**, which resets to the image's
versions.

## podman-nested

Rootless Podman inside the rootless Podman devcontainer, no `--privileged`.
The example config adds:

| runArg | Why |
|---|---|
| `--device=/dev/fuse` | `fuse-overlayfs` storage for nested containers |
| `--device=/dev/net/tun` | `pasta` networking for nested containers |
| `--security-opt=label=disable` | SELinux hosts only (Fedora/RHEL); harmless elsewhere |

and:

- `postStartCommand: start-podman-socket` starts the Podman API socket inside
  the container, with `DOCKER_HOST` preset, so `docker-compose`, testcontainers and
  other Docker SDKs work.
- A named volume `podman-${devcontainerId}` for nested images, **one per project**.
  Pulled images survive container rebuilds, and projects can't tamper with each
  other's images. Remove old ones with `podman volume ls` / `podman volume rm`.

Known limitations:

- Nested containers share the devcontainer's `/proc` (a fresh one can't be mounted
  without `--privileged`), so they can see the devcontainer's processes.
- Resource limits (`--memory`, `--cpus`, compose `deploy.resources`) may not apply,
  since there's no cgroup delegation inside the devcontainer.
- Nested containers share the devcontainer's hostname, so `--hostname` and compose
  `hostname:` aren't supported. The outer seccomp profile blocks `sethostname`.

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
- **Dev server unreachable:** listen on `0.0.0.0`. `--network host` means the
  VM's network, not the host's.

## Developing

- `.devcontainer/` builds `base/` locally, so you can work on this repo in its own image.
- `scripts/test-local.sh` builds both images with Podman and smoke-tests nested
  Podman, the docker shim, networking and compose. Run it on the host.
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
