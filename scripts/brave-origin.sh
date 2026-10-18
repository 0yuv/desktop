#!/bin/sh
# brave-origin at 1.0 scale (XWayland crisp under force_zero_scaling).
exec env NIXOS_OZONE_WL= XCURSOR_THEME=pluscursor XCURSOR_SIZE=24 /run/current-system/sw/bin/brave-origin --ozone-platform=x11 --force-device-scale-factor=1.0 "$@"
