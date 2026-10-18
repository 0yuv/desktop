#!/usr/bin/env bash
# Toggle nightlight screen temperature via hyprsunset.
# Adapted from Omarchy's omarchy-toggle-nightlight: stock `hyprctl
# hyprsunset temperature` (no omarchy-shell refresh, plain hyprsunset
# spawn instead of `uwsm-app -- hyprsunset`).
# Usage: nightlight [toggle|--status]

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

ON_TEMP=4000
OFF_TEMP=6500
IDENTITY_TEMP=6000

current_temp() {
  local output
  output=$(hyprctl hyprsunset temperature 2>/dev/null) || return
  grep -oE '[0-9]+' <<<"$output" | head -n1
}

if [[ ${1:-} == "--status" || ${1:-} == "status" ]]; then
  temp=$(current_temp || true)
  if [[ -n $temp ]] && ((temp < IDENTITY_TEMP)); then
    printf 'on (%sK)\n' "$temp"
  else
    printf 'off (%sK)\n' "${temp:-unknown}"
  fi
  exit 0
fi

if ! pgrep -x hyprsunset >/dev/null; then
  setsid hyprsunset >/dev/null 2>&1 &
  sleep 0.5
fi

CURRENT_TEMP=$(current_temp || true)

if [[ -z $CURRENT_TEMP || $CURRENT_TEMP == "$OFF_TEMP" ]]; then
  TARGET_TEMP=$ON_TEMP
else
  TARGET_TEMP=$OFF_TEMP
fi

for _ in {1..10}; do
  hyprctl hyprsunset temperature "$TARGET_TEMP" >/dev/null 2>&1
  sleep 0.2
  [[ $(current_temp || true) == "$TARGET_TEMP" ]] && break
done

notify-send -i weather-clear-night "Nightlight" "$TARGET_TEMP K"
