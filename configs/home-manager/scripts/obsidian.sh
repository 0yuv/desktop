#!/bin/sh
# Obsidian at a custom scale (XWayland + force_zero_scaling).
exec env NIXOS_OZONE_WL= XCURSOR_THEME=pluscursor XCURSOR_SIZE=24 /run/current-system/sw/bin/obsidian --ozone-platform=x11 --force-device-scale-factor=1.0 "$@"
