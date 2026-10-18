#!/usr/bin/env bash
# Vanilla wofi power menu — monochrome text list, no icons.
# Usage: power-menu

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

choice="$(printf 'lock\nlogout\nsuspend\nreboot\nshutdown' | wofi --dmenu --prompt 'power:' --lines 5)" || exit 0

case "$choice" in
lock) hyprlock ;;
logout) hyprctl dispatch exit ;;
suspend) systemctl suspend ;;
reboot) systemctl reboot ;;
shutdown) systemctl poweroff ;;
esac
