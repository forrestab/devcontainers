# Glossary

**devcontainer**: a container started from one of this repo's images by a
`devcontainer.json` (VS Code or the devcontainer CLI), where the agents run.
Under Kata it is also a microVM: "the devcontainer" and "the guest VM" are the
same thing seen from inside and from the host.

**guest VM**: the Kata microVM a devcontainer runs in, with its own guest
kernel, cgroups and `/proc`. The isolation boundary (ADR 0001). Privilege
"in the guest" means over the guest kernel, not the host's.

**host**: the machine running Docker and Kata. Agents must never reach it
except through the workspace and transcript bind mounts.

**inner dockerd**: the Docker daemon running inside a `dind` devcontainer. Not
the host's Docker; the host's socket is never mounted.

**nested container**: a container started by the inner dockerd, inside the
guest VM. Runs on runc within the guest.

**release**: one build of both images, named by its build date (`2026.12.10`,
then `2026.12.10-2` for a later build that day), which records the agent and
Docker versions each image contains. Versions float, so a release is a
snapshot, not a pinned set.

**shared volumes**: `claude-shared` and `codex-shared`, the named volumes every
devcontainer mounts for agent logins, settings and plugins (ADR 0003).
