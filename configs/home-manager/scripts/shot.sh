#!/usr/bin/env bash
# Take a screenshot via the frozen smart picker.
# Replaces Omarchy's omarchy-capture-screenshot (which wraps the
# Arch-only `omasnap`) with stock grim + slurp + wl-copy.
# Usage: shot [smart|region|windows|fullscreen] [copy|save]

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

MODE="${1:-smart}"
ACTION="${2:-copy}"
SAVE_DIR="/home/yuv/temp"

case "$MODE" in smart | region | windows | fullscreen) ;; *)
  echo "Usage: shot [smart|region|windows|fullscreen] [copy|save]" >&2
  exit 1
  ;;
esac
case "$ACTION" in copy | save) ;; *)
  echo "Usage: shot [smart|region|windows|fullscreen] [copy|save]" >&2
  exit 1
  ;;
esac

mkdir -p "$SAVE_DIR"

GEO=""
if [[ $MODE != fullscreen ]]; then
  GEO="$(/home/yuv/bin/shot-region "$MODE")" || exit 1
fi

GRIM_ARGS=()
[[ -n $GEO ]] && GRIM_ARGS=(-g "$GEO")

if [[ $ACTION == copy ]]; then
  grim "${GRIM_ARGS[@]}" - | wl-copy
  notify-send -i camera-photo "Screenshot copied to clipboard"
else
  FILE="$SAVE_DIR/screenshot_$(date +%s).png"
  grim "${GRIM_ARGS[@]}" "$FILE"
  wl-copy <"$FILE"
  notify-send -i camera-photo "Screenshot saved" "$FILE"
fi
