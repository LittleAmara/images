#!/bin/env bash
# Runs inside a booted node. Fails if anything on the system is set up to
# apply a bootc update by itself (pull + reboot), bypassing kured's drain
# and lock. Also fails if updates are no longer downloaded.
#
# Checks behaviour, not unit names: every timer, path and service that is
# enabled (by symlink, preset or generator) or running is followed to what
# it executes. A renamed or new upstream updater is caught as well.
# Looks at what is enabled, not only what runs: bootc's units have
# ConditionPathExists=/run/ostree-booted, so they never start in an
# ephemeral (non-ostree) VM even when enabled.
set -euo pipefail
export SYSTEMD_PAGER= SYSTEMD_COLORS=0

pattern='bootc (upgrade|update|switch)[^;]*--apply'
bad=0

check() { # $1 = service unit, $2 = what starts it
    if systemctl show -p ExecStart -p ExecStartPre -p ExecStartPost --value "$1" \
        | grep -qE "$pattern"; then
        echo "FAIL: $1 auto-applies updates (started by: $2)"
        bad=1
    fi
}

# Unit files that will start on their own: enabled (symlink, preset,
# generator...), plus anything running. "static" units have no [Install]
# section and only run when triggered; $2 says whether to count them
# (yes for timers/paths, no for services, which are reached via triggers).
startable() { # $1 = comma-separated unit types, $2 = include static (yes/no)
    local skip='disabled|masked|masked-runtime|indirect|bad'
    [ "$2" = yes ] || skip="$skip|static"
    systemctl list-unit-files --type="$1" --no-legend --plain \
        | awk -v skip="^($skip)\$" '$2 !~ skip {print $1}'
    systemctl list-units --type="$1" --state=active,activating,failed --no-legend --plain \
        | awk '{print $1}'
}

for trigger in $(startable timer,path yes | sort -u); do
    case "$trigger" in *@.*) continue ;; esac  # templates: no instance to inspect
    for unit in $(systemctl show -p Triggers --value "$trigger"); do
        check "$unit" "$trigger"
    done
done

for unit in $(startable service no | sort -u); do
    case "$unit" in *@.*) continue ;; esac
    check "$unit" "enabled or running at boot"
done

# Without this timer, nodes would silently stop getting updates
if [ "$(systemctl show -p WantedBy --value bootc-download-update.timer)" != timers.target ]; then
    echo "FAIL: bootc-download-update.timer doesn't start at boot"
    bad=1
fi

if [ "$bad" -eq 0 ]; then
    echo "OK: nothing auto-applies bootc updates"
fi
exit "$bad"
