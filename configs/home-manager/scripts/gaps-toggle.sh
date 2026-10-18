#!/usr/bin/env bash
# Toggle gaps to zero and back.
# Adapted from Omarchy's omarchy-hyprland-window-gaps-toggle: re-expressed
# with stock `hyprctl keyword` (Omarchy used its Lua toggle shim).
# Usage: gaps-toggle

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

STATE_FILE="${XDG_RUNTIME_DIR:-/tmp}/yuv-gaps-off"

if [[ -f $STATE_FILE ]]; then
  hyprctl keyword general:gaps_in 3 >/dev/null
  hyprctl keyword general:gaps_out 3 >/dev/null
  rm -f "$STATE_FILE"
  notify-send -i view-grid "Gaps on"
else
  hyprctl keyword general:gaps_in 0 >/dev/null
  hyprctl keyword general:gaps_out 0 >/dev/null
  touch "$STATE_FILE"
  notify-send -i view-grid "Gaps off"
fi
