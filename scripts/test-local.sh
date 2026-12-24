#!/usr/bin/env bash
# Build both images locally and test them through their *example* configs
# (base/devcontainer.json, dind/devcontainer.json), so what's tested is exactly
# what ships: only the image is swapped for the local build.
#
# Run on the HOST (needs docker with the kata runtime, and the devcontainer
# CLI: VS Code → "Dev Containers: Install devcontainer CLI").
#
#   scripts/test-local.sh          # both
#   scripts/test-local.sh dind     # just one
set -euo pipefail
cd "$(dirname "$0")/.."

for cmd in docker devcontainer lsblk; do
  command -v "$cmd" >/dev/null || { echo "missing on host: $cmd" >&2; exit 1; }
done

[ $# -gt 0 ] || set -- base dind
targets=("$@")

docker build -t devcontainers-test/base:dev base
docker build -t devcontainers-test/dind:dev \
  --build-arg BASE_IMAGE=devcontainers-test/base:dev dind

cleanup=()
trap 'for c in "${cleanup[@]}"; do eval "$c" || true; done' EXIT

# Start a target from its example config with the local image.
# Sets: ws (workspace folder), cid (container id)
up() {
  local name=$1
  ws=$(mktemp -d "${TMPDIR:-/tmp}/devcontainers-test-$name.XXXXXX")
  mkdir "$ws/.devcontainer"
  sed "s#\"image\": \"[^\"]*\"#\"image\": \"devcontainers-test/$name:dev\"#" \
    "$name/devcontainer.json" > "$ws/.devcontainer/devcontainer.json"
  grep -q "devcontainers-test/$name:dev" "$ws/.devcontainer/devcontainer.json" \
    || { echo "could not swap the image in $name/devcontainer.json" >&2; exit 1; }

  echo "=== $name: devcontainer up"
  cid=$(devcontainer up --workspace-folder "$ws" --remove-existing-container \
          | tail -1 | sed -n 's/.*"containerId":"\([^"]*\)".*/\1/p')
  [ -n "$cid" ] || { echo "devcontainer up failed for $name" >&2; exit 1; }
  cleanup+=("docker rm -f $cid >/dev/null; rm -rf '$ws'")
}

run_in() { devcontainer exec --workspace-folder "$ws" bash -c "$1"; }

# Outside checks: really in a Kata VM, really not privileged
check_outside() {
  local got
  got=$(docker inspect -f '{{.HostConfig.Runtime}} {{.HostConfig.Privileged}}' "$cid")
  [ "$got" = "kata false" ] || { echo "FAIL: runtime/privileged is '$got', want 'kata false'" >&2; exit 1; }
  echo "ok: kata false"
}

# Checks shared by every image
COMMON='
set -euo pipefail
echo "--- versions"
codex --version; claude --version; gh --version | head -1
echo "--- in a VM";   [ "$(uname -r)" != "$HOST_KERNEL" ]; echo "ok: guest kernel $(uname -r)"
echo "--- uid";       [ "$(id -u)" = 1000 ]; echo "ok: $(id -un) 1000"
echo "--- ownership"; [ "$(stat -c %u ~/.claude ~/.codex | sort -u)" = 1000 ]; echo "ok"
# Host block devices must never reach the guest (they would with --privileged)
echo "--- no host block devices"
for d in $HOST_BLOCKDEVS; do
  if grep -qw "$d" /proc/partitions; then echo "FAIL: host device $d visible in guest" >&2; exit 1; fi
done
echo ok
'

DIND='
set -euo pipefail
echo "--- versions"
docker --version; docker compose version --short; docker buildx version
echo "--- inner dockerd"; docker info -f "ok: storage driver {{.Driver}}"
echo "--- nested run";    docker run --rm alpine echo ok
echo "--- network";       docker run --rm alpine wget -qO- https://example.com >/dev/null; echo ok
echo "--- hostname";      [ "$(docker run --rm --hostname nested-test alpine hostname)" = nested-test ]; echo ok
echo "--- own /proc";     [ "$(docker run --rm alpine cat /proc/1/comm)" = cat ]; echo ok
# Non-root nested containers need SYS_PTRACE (docs/adr/0002); root ones work without it
echo "--- non-root run";  docker run --rm --user 1000 alpine echo ok
for u in 0 1000; do
  echo "--- exec (uid $u)"
  c=$(docker run -d --user "$u" alpine sleep 300)
  docker exec "$c" echo ok
  docker rm -f "$c" >/dev/null
done
echo "--- memory limit"
got=$(docker run --rm --memory=64m alpine cat /sys/fs/cgroup/memory.max)
if [ "$got" = 67108864 ]; then echo ok; else echo "WARN: memory.max is $got (known limitation if this persists)"; fi
echo "--- build"
mkdir -p /tmp/build-test
printf "FROM alpine\nRUN echo built > /built\n" > /tmp/build-test/Dockerfile
docker build -q -t build-test /tmp/build-test >/dev/null
[ "$(docker run --rm build-test cat /built)" = built ]; echo ok
echo "--- compose"
cat > /tmp/compose.yml <<EOF
services:
  hello:
    image: alpine
    command: echo ok
EOF
docker compose -f /tmp/compose.yml up --abort-on-container-exit
docker compose -f /tmp/compose.yml down
echo "--- compose healthcheck (non-root)"
cat > /tmp/compose-health.yml <<EOF
services:
  healthy:
    image: alpine
    user: "1000"
    command: sleep 300
    healthcheck:
      test: ["CMD", "true"]
      interval: 1s
      retries: 5
EOF
docker compose -f /tmp/compose-health.yml up --wait --wait-timeout 60
docker compose -f /tmp/compose-health.yml down -t 1
echo ok
'

host_env="HOST_KERNEL=$(uname -r) HOST_BLOCKDEVS='$(lsblk -dno NAME | grep -Ev '^(loop|zram|sr)' | tr '\n' ' ')'"

for t in "${targets[@]}"; do
  up "$t"
  check_outside
  run_in "$host_env; $COMMON"
  if [ "$t" = dind ]; then run_in "$DIND"; fi
  echo "=== $t: all passed"
done
