#!/usr/bin/env bash
# Show or adjust backlight brightness with notify-send OSD.
# Ported from Omarchy's omarchy-brightness-display: stripped to the
# kernel-backlight path (no Apple/DDC/monitor-focus helpers needed on
# this single-panel laptop). Keeps the non-uniform step (1% at or below
# 5%, else 5%) and the flock anti-race on key repeat.
# Usage: bright [--no-osd] [+5%|5%-|+1%|1%-|N%]

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

no_osd=0
while (($# > 0)); do
  case "$1" in
  --no-osd)
    no_osd=1
    shift
    ;;
  *)
    break
    ;;
  esac
done

pick_device() {
  brightnessctl --list 2>/dev/null | grep -oP "Device '\K[^']+" | head -1
}

backlight_pct() {
  brightnessctl -d "$1" -m 2>/dev/null | awk -F, '{ gsub("%", "", $4); print $4; found=1 } END{ exit !found }'
}

device="$(pick_device)"
[[ -n $device ]] || exit 1

if (($# == 0)); then
  backlight_pct "$device"
  exit
fi

step="$1"

exec {lock_fd}>"${XDG_RUNTIME_DIR:-/tmp}/yuv-bright.lock"
flock -n "$lock_fd" || exit 0

current="$(backlight_pct "$device")" || exit 1

case "$step" in
+5%)
  if ((current < 5)); then target=$((current + 1)); else target=$((current + 5)); fi
  ((target > 100)) && target=100
  step="$target%"
  ;;
5%-)
  if ((current <= 5)); then target=$((current - 1)); else target=$((current - 5)); fi
  ((target < 1)) && target=1
  step="$target%"
  ;;
+1%)
  target=$((current + 1))
  ((target > 100)) && target=100
  step="$target%"
  ;;
1%-)
  target=$((current - 1))
  ((target < 1)) && target=1
  step="$target%"
  ;;
esac

brightnessctl -d "$device" set "$step" >/dev/null

((no_osd)) || {
  new_pct="$(backlight_pct "$device")"
  hyprctl notify 1 1200 "cccccc" "Brightness $new_pct%" >/dev/null 2>&1 || true
}
