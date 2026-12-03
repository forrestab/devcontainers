# devcontainers

My personal devcontainer images for running coding agents (Claude Code, Codex)
inside a container instead of on the host. Public for convenience. Use them if
they fit, but they're tuned for my setup (rootless Podman on Linux, amd64).

**The point is isolation:** the container is the boundary between the agents and
the host. Nothing here mounts the host's container socket.

| Image | What's in it |
|---|---|
| `ghcr.io/forrestab/devcontainers/base` | Ubuntu 26.04 devcontainer base, Node 24, Codex, Claude Code, `gh` |
| `ghcr.io/forrestab/devcontainers/podman-nested` | `base` + rootless Podman, `docker` (→ podman), `docker-compose` |

## Using an image

Copy the example config into your project:

- [`base/devcontainer.json`](base/devcontainer.json)
- [`podman-nested/devcontainer.json`](podman-nested/devcontainer.json)

to `<your-project>/.devcontainer/devcontainer.json`, then "Reopen in Container".

Both examples bind-mount `~/.claude` and `~/.codex` from the host, so agent
logins and settings are shared across projects. The workspace is mounted at the
**same path** as on the host, so agent session history lines up.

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
podman inspect ghcr.io/forrestab/devcontainers/base:latest \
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

## Not on rootless Podman?

The examples assume **rootless Podman with host UID 1000**:
`--userns=keep-id` maps your host user onto `vscode` (UID 1000) and
`updateRemoteUserUID: false` stops the devcontainer CLI from re-mapping it.

- **Docker:** remove `--userns=keep-id` and `updateRemoteUserUID: false` (let the
  devcontainer CLI match UIDs instead). `podman-nested` is untested under Docker.
- **Host UID other than 1000:** use `--userns=keep-id:uid=1000,gid=1000`.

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
