#!/usr/bin/env bash
# Build both images locally with Podman and smoke-test nested Podman,
# the docker shim, and docker-compose. Run on the HOST (not in a devcontainer).
#
# Try fewer flags by overriding RUN_ARGS, e.g.:
#   RUN_ARGS="--device /dev/fuse --device /dev/net/tun" scripts/test-local.sh
set -euo pipefail
cd "$(dirname "$0")/.."

RUN_ARGS=${RUN_ARGS:-"--device /dev/fuse --device /dev/net/tun --security-opt label=disable"}
vol=devcontainers-test-storage

podman build -t localhost/devcontainers/base:dev base
podman build -t localhost/devcontainers/podman-nested:dev \
  --build-arg BASE_IMAGE=localhost/devcontainers/base:dev podman-nested

trap 'podman volume rm -f "$vol" >/dev/null' EXIT

# shellcheck disable=SC2086
podman run --rm --userns=keep-id --user vscode $RUN_ARGS \
  -v "$vol:/home/vscode/.local/share/containers" \
  localhost/devcontainers/podman-nested:dev bash -c '
set -euo pipefail
echo "--- versions"
node --version; codex --version; claude --version; gh --version | head -1
podman --version; docker-compose version --short

echo "--- id mapping"
ls -l /usr/bin/newuidmap /usr/bin/newgidmap
getcap /usr/bin/newuidmap /usr/bin/newgidmap
cat /proc/self/uid_map

# Each check is its own command so set -e stops at the first failure
echo "--- socket";       start-podman-socket; echo "ok: $DOCKER_HOST"
echo "--- nested podman"; podman run --rm docker.io/library/alpine echo ok
echo "--- docker shim";   docker run --rm docker.io/library/alpine echo ok
echo "--- network";       podman run --rm docker.io/library/alpine wget -qO- https://example.com >/dev/null; echo ok
echo "--- compose"
cat > /tmp/compose.yml <<EOF
services:
  hello:
    image: docker.io/library/alpine
    command: echo ok
EOF
docker-compose -f /tmp/compose.yml up --abort-on-container-exit
docker-compose -f /tmp/compose.yml down
echo "--- all passed"
'
