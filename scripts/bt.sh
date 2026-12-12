#!/usr/bin/env bash
# Bluetooth for the bar, time-bounded.
#
# The built-in waybar module blocks on the BlueZ object manager and segfaults
# the whole bar when bluetoothd is wedged. This module only ever waits two
# seconds per call, so a stuck daemon downgrades the button to "blt ?" instead
# of taking the bar down with it.
set -uo pipefail

bt() { timeout 2 bluetoothctl "$@" 2>/dev/null; }

show=$(bt show)
if [ -z "$show" ]; then
    printf '{"text":"blt ?","class":"off","tooltip":"BlueZ is not responding"}\n'
    exit 0
fi

powered=$(printf '%s\n' "$show" | sed -n 's/^[[:space:]]*Powered: \(yes\|no\)/\1/p' | head -1)
if [ "$powered" != "yes" ]; then
    printf '{"text":"blt off","class":"off","tooltip":"Bluetooth off"}\n'
    exit 0
fi

connected=$(bt devices Connected | wc -l)
if [ "$connected" -gt 0 ]; then
    printf '{"text":"blt up","class":"on","tooltip":"%s connected"}\n' "$connected"
else
    printf '{"text":"blt on","class":"on","tooltip":"Bluetooth on"}\n'
fi
