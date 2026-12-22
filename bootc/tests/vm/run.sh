#!/bin/bash
# Boot an image in an ephemeral VM and run no-auto-apply.sh inside it.
#
#   run.sh <image>
#
# Not `bcvk ephemeral run-ssh`: it logs in as root, which the image's sshd
# refuses. `--execute` runs the check as a systemd unit instead, but:
# - bcvk returns 0 whatever the command returns, so success is the check's
#   exact OK line, and anything else (no output, no boot) is a failure;
# - the VM only powers off when the command succeeds, hence `|| true`.
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: $0 <image>" >&2; exit 2; }
image=$1
dir=$(cd "$(dirname "$0")" && pwd)

name=vm-test-$$
trap 'podman rm -f "$name" >/dev/null 2>&1 || true' EXIT

log=$(mktemp)
timeout 240 bcvk ephemeral run --rm --name "$name" --ro-bind "$dir:tests" \
    --execute "/bin/bash -c '/bin/bash /run/virtiofs-mnt-tests/no-auto-apply.sh || true'" \
    "$image" > "$log" 2>&1 || echo "bcvk exited with an error or timed out" >> "$log"
cat "$log"
result=0
grep -qx 'OK: nothing auto-applies bootc updates' "$log" || result=1
rm -f "$log"
exit "$result"
