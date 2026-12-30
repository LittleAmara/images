#!/bin/bash
# test.sh <image>: every tool the jobs need is there and runs, and not as root by default
set -euo pipefail

in_image() {
  podman run --rm --network none --entrypoint "$1" "$image" "${@:2}"
}

image=$1
# What system-upgrade-controller runs for a drain: arguments only, no command
podman run --rm --network none "$image" version --client
in_image jq --version
[ "$(in_image id -u)" != 0 ]
in_image nsenter --help 2>&1 | grep -- '-t PID' >/dev/null
in_image sh -c 'set -o pipefail; ! false | true'
echo "OK: all the tools work"
