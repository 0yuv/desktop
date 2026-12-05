#!/usr/bin/env bash
exec env NIXOS_OZONE_WL= XCURSOR_THEME=pluscursor XCURSOR_SIZE=24 /run/current-system/sw/bin/brave-origin --ozone-platform=x11 --force-device-scale-factor=1.1 "$@"
