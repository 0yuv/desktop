#!/usr/bin/env bash
# Vanilla clipboard history via wl-paste + a flat history file.
# No cliphist dependency: `clip-save` runs in the background watching
# wl-paste, `clip-menu` picks via wofi and re-types with wtype.
# Usage: clip-save | clip-menu

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

HIST="$HOME/.local/state/hypr/clip-history"
mkdir -p "$(dirname "$HIST")"
touch "$HIST"

case "${1:-menu}" in
save)
  wl-paste --watch sh -c '
    HIST="$HOME/.local/state/hypr/clip-history"
    entry="$(wl-paste 2>/dev/null | head -c 500 | tr "\n" " " | head -c 200)"
    [ -n "$entry" ] || exit 0
    grep -qxF "$entry" "$HIST" 2>/dev/null && exit 0
    printf "%s\n" "$entry" >> "$HIST"
    tail -50 "$HIST" > "$HIST.tmp" && mv "$HIST.tmp" "$HIST"
  ' &
  ;;
menu)
  [ -s "$HIST" ] || {
    hyprctl notify 1 1500 "cccccc" "Clipboard history is empty" >/dev/null 2>&1 || true
    exit 0
  }
  pick="$(tac "$HIST" | wofi --dmenu --prompt 'clip:' --lines 10)" || exit 0
  [ -n "$pick" ] || exit 0
  printf '%s' "$pick" | wl-copy
  hyprctl notify 1 1200 "cccccc" "Copied back to clipboard" >/dev/null 2>&1 || true
  ;;
esac
