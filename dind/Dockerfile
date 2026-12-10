# CI passes the exact base build (by digest); locally this defaults to the published image
ARG BASE_IMAGE=ghcr.io/forrestab/devcontainers/base:latest
FROM ${BASE_IMAGE}

USER root

# Docker Engine from Docker's apt repo (Ubuntu's docker.io lags behind on
# engine, compose and buildx). The daemon runs inside the devcontainer's Kata
# VM, unprivileged from the host's point of view (see docs/adr/0002).
RUN install -m 0755 -d /etc/apt/keyrings \
 && curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc \
 && chmod a+r /etc/apt/keyrings/docker.asc \
 && . /etc/os-release \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
      > /etc/apt/sources.list.d/docker.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
      iptables \
 && rm -rf /var/lib/apt/lists/* \
 # Access to the inner daemon only; it never reaches the host's Docker
 && usermod -aG docker vscode

COPY start-dockerd.sh /usr/local/bin/start-dockerd
RUN chmod 755 /usr/local/bin/start-dockerd

USER vscode
