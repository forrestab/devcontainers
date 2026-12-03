#!/usr/bin/env bash
# Start the rootless Podman API socket so docker-compose and Docker SDKs
# (testcontainers, etc.) work via $DOCKER_HOST. Run from postStartCommand.
set -euo pipefail

: "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR must be set}"
sock="$XDG_RUNTIME_DIR/podman/podman.sock"

# The runtime dir lives in /tmp, which survives a container stop/start while
# the processes don't. Start clean so Podman doesn't trust stale runtime state.
rm -rf "$XDG_RUNTIME_DIR"
mkdir -p -m 700 "$XDG_RUNTIME_DIR/podman"

nohup podman system service --time=0 "unix://$sock" \
  > "$XDG_RUNTIME_DIR/podman-service.log" 2>&1 &

for _ in $(seq 50); do
  [ -S "$sock" ] && exit 0
  sleep 0.1
done
echo "podman socket did not appear. Service log ($XDG_RUNTIME_DIR/podman-service.log):" >&2
cat "$XDG_RUNTIME_DIR/podman-service.log" >&2
exit 1
