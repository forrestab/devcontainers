# Node: major version pinned, patch updates on rebuild
FROM docker.io/library/node:24-bookworm-slim AS node

FROM mcr.microsoft.com/devcontainers/base:ubuntu26.04

# Node + npm, copied from the official image
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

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

# Both agent CLIs live in the user's home so they can update themselves
# inside a running container:
# - Codex: npm global prefix set to ~/.local (npm i -g @openai/codex works as vscode)
# - Claude Code: native installer, which auto-updates
RUN mkdir -p ~/.claude ~/.codex ~/.local \
 && npm config set prefix ~/.local \
 && npm install -g @openai/codex \
 && curl -fsSL https://claude.ai/install.sh | bash
