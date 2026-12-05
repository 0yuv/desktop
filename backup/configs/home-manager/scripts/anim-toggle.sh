#!/usr/bin/env bash
# Toggle animations, blur and shadows (for weak-GPU sessions).
# Adapted from Omarchy's omarchy-toggle-animations: re-expressed with
# stock `hyprctl keyword` + a runtime state file (Omarchy used its Lua
# toggle shim + i18n notification helper).
# Usage: anim-toggle [toggle|on|off]

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

STATE_FILE="${XDG_RUNTIME_DIR:-/tmp}/yuv-no-animations"

animations_off() {
  [[ -f $STATE_FILE ]]
}

set_off() {
  hyprctl keyword animations:enabled false >/dev/null
  hyprctl keyword decoration:blur:enabled false >/dev/null
  hyprctl keyword decoration:shadow:enabled false >/dev/null
  touch "$STATE_FILE"
}

set_on() {
  hyprctl keyword animations:enabled true >/dev/null
  hyprctl keyword decoration:blur:enabled true >/dev/null
  hyprctl keyword decoration:shadow:enabled true >/dev/null
  rm -f "$STATE_FILE"
}

case "${1:-toggle}" in
toggle)
  if animations_off; then set_on; else set_off; fi
  ;;
on) set_on ;;
off) set_off ;;
*)
  echo "Usage: anim-toggle [toggle|on|off]" >&2
  exit 1
  ;;
esac

if animations_off; then
  notify-send -i video-display "Animations disabled" || true
else
  notify-send -i video-display "Animations enabled" || true
fi
