#!/usr/bin/env bash
# Toggle transparency on the focused window.
# Adapted from Omarchy's omarchy-hyprland-window-transparency-toggle:
# re-expressed with stock `hyprctl setprop` (Omarchy used its Lua tag shim),
# toggling between the config default and fully opaque per address.
# Usage: opacity-toggle

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

addr=$(hyprctl activewindow -j | jq -r '.address // empty')
[[ -n $addr ]] || exit 0

opaque_now=$(hyprctl getprop "address:$addr" opaque 2>/dev/null | grep -oE 'true|false' | head -1)

if [[ $opaque_now == "true" ]]; then
  hyprctl setprop "address:$addr" opaque false >/dev/null
else
  hyprctl setprop "address:$addr" opaque true >/dev/null
fi
