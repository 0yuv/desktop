#!/usr/bin/env bash
# Vanilla clipboard history via wl-paste + a flat history file.
# No cliphist dependency: `clip save` runs in the background watching wl-paste;
# the clipboard panel reads the history and copies entries back.
# Usage: clip save

set -euo pipefail
export PATH="$HOME/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

HIST="$HOME/.local/state/hypr/clip-history"
mkdir -p "$(dirname "$HIST")"
touch "$HIST"

case "${1:-}" in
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
*)
  echo "usage: clip save" >&2
  exit 1
  ;;
esac
