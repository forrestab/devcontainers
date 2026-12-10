# Pinned by digest; Dependabot opens a PR when the tag moves, and merging it
# rebuilds the images. OS updates arrive only that way: nothing here upgrades
# packages, so leaving those PRs unmerged leaves the OS unpatched.
FROM mcr.microsoft.com/devcontainers/base:ubuntu26.04@sha256:e15941f70f26542ef9b0ef4bb64f88b8ecdfe8c3372e730ab6e405792805e742

# GitHub CLI from GitHub's apt repo (Ubuntu's own package lags far behind)
RUN mkdir -p -m 755 /etc/apt/keyrings \
 && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
      -o /etc/apt/keyrings/githubcli-archive-keyring.gpg \
 && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
      > /etc/apt/sources.list.d/github-cli.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends gh \
 && rm -rf /var/lib/apt/lists/*

USER vscode
ENV PATH=/home/vscode/.local/bin:$PATH

# Both agent CLIs use their native installers and live in the user's home, so
# they can update themselves inside a running container.
#
# Codex's installer keeps its binaries in $CODEX_HOME/packages, i.e. ~/.codex,
# but at runtime ~/.codex is the codex-shared volume, which would hide the
# image's binaries (or freeze every container on whatever version first landed
# in the volume). So ~/.codex/packages is a symlink to ~/.local/share/codex,
# which stays in the container, like Claude Code's ~/.local/share/claude.
# Docker copies the symlink into a new, empty codex-shared volume; an existing
# volume without it gives "codex: not found" (see README troubleshooting).
# Codex's app-server daemon state (app-server-daemon, app-server-control) can't
# be moved the same way: Codex refuses those directories if they are symlinks.
# This depends on Codex's layout: recheck it if Codex's install changes.
RUN mkdir -p ~/.claude ~/.codex ~/.local/share/codex \
 && ln -s ~/.local/share/codex ~/.codex/packages \
 && curl -fsSL https://chatgpt.com/codex/install.sh | sh \
 && curl -fsSL https://claude.ai/install.sh | bash
