#!/usr/bin/env bash
# Start the inner Docker daemon in an unprivileged Kata devcontainer.
# Run as root from postStartCommand (`sudo start-dockerd`), on every start.
# Everything here touches the guest VM's own cgroups and /proc, never the host's.
# Reference: the `dind` and `dockerd-entrypoint.sh` scripts in docker:dind.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "start-dockerd must run as root (sudo start-dockerd)" >&2
  exit 1
fi

log=/var/log/dockerd.log
sock=/var/run/docker.sock

# Already running (postStartCommand re-run without a restart)
if docker info >/dev/null 2>&1; then
  exit 0
fi

# Without --privileged, Docker mounts these read-only. dockerd needs to create
# /sys/fs/cgroup/init (needs --cgroupns=private, so this is the guest's own
# cgroup tree) and to write net.ipv4.ip_forward plus per-interface sysctls.
mount -o remount,rw /sys/fs/cgroup
mount -o remount,rw /proc/sys

# cgroup v2 nesting: a cgroup with processes in it can't delegate controllers,
# so move every process out of the root into an "init" leaf, then enable all
# controllers for the children dockerd will create.
if [ -f /sys/fs/cgroup/cgroup.controllers ]; then
  mkdir -p /sys/fs/cgroup/init
  # Processes can come and go while we move them; retry until the root is empty
  for _ in $(seq 10); do
    xargs -rn1 < /sys/fs/cgroup/cgroup.procs > /sys/fs/cgroup/init/cgroup.procs 2>/dev/null || true
    [ -s /sys/fs/cgroup/cgroup.procs ] || break
  done
  sed -e 's/ / +/g' -e 's/^/+/' < /sys/fs/cgroup/cgroup.controllers \
    > /sys/fs/cgroup/cgroup.subtree_control
fi

# /var/run survives a container stop/start while the processes don't. Clear
# runtime state so dockerd and its containerd don't trust stale pidfiles.
rm -rf /var/run/docker /var/run/docker.pid "$sock"

nohup dockerd > "$log" 2>&1 &

for _ in $(seq 100); do
  docker info >/dev/null 2>&1 && exit 0
  sleep 0.2
done
echo "dockerd did not come up. Log ($log):" >&2
cat "$log" >&2
exit 1
