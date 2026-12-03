# CI passes the exact base build (sha tag); locally this defaults to the published image
ARG BASE_IMAGE=ghcr.io/forrestab/devcontainers/base:latest
FROM ${BASE_IMAGE}

USER root

# Rootless Podman + Docker compatibility.
# - podman's recommended packages pull in its runtime stack (crun, netavark, ...)
# - passt: rootless networking (Podman 5 default)
# - fuse-overlayfs: overlay storage on top of the container's own overlay fs
# - podman-docker: `docker` runs podman; docker-compose-v2: the real compose
RUN apt-get update \
 && apt-get install -y \
      podman podman-docker docker-compose-v2 \
      fuse-overlayfs uidmap passt \
 && rm -rf /var/lib/apt/lists/* \
 # Expose compose as a standalone `docker-compose` command too
 && ln -s /usr/libexec/docker/cli-plugins/docker-compose /usr/local/bin/docker-compose \
 # Silence podman-docker's "Emulate Docker CLI" banner
 && touch /etc/containers/nodocker \
 # Subordinate IDs must fit inside the 65536 IDs the outer --userns=keep-id
 # maps into this container (vscode itself is 1000). Overwrites useradd's default
 # 100000:65536 range, which lies outside that mapping.
 && printf 'vscode:1:999\nvscode:1001:64535\n' | tee /etc/subuid > /etc/subgid \
 # Ubuntu grants newuidmap/newgidmap privileges via file capabilities, which are
 # tied to the user namespace the image was built in and ignored when it runs in
 # another one (e.g. rootless build, then --userns=keep-id). setuid works anywhere.
 && chmod u+s /usr/bin/newuidmap /usr/bin/newgidmap

COPY start-podman-socket.sh /usr/local/bin/start-podman-socket
RUN chmod 755 /usr/local/bin/start-podman-socket

USER vscode

COPY --chown=vscode:vscode config/containers.conf config/storage.conf /home/vscode/.config/containers/
# Pre-create the storage dir so a named volume mounted here is copied up
# owned by vscode instead of root
RUN mkdir -p /home/vscode/.local/share/containers

# The Podman API socket, started by postStartCommand (see start-podman-socket)
ENV XDG_RUNTIME_DIR=/tmp/xdg-runtime-vscode \
    DOCKER_HOST=unix:///tmp/xdg-runtime-vscode/podman/podman.sock
# Podman refuses to run if XDG_RUNTIME_DIR is missing, so it must exist before
# start-podman-socket runs (which recreates it clean on every container start)
RUN install -d -m 700 "$XDG_RUNTIME_DIR"
