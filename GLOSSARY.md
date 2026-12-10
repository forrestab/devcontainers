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

**release**: one build of both images, named by its build date. Versions
float, so a release is a snapshot of what the images contained that day, not a
pinned set.

**shared volumes**: `claude-shared` and `codex-shared`, the named volumes every
devcontainer mounts for agent logins, settings and plugins (ADR 0003).
