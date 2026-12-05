#!/usr/bin/env bash
# Show or adjust display brightness with a Hyprland OSD notification.
# Ported from Omarchy's omarchy-brightness-display: kernel-backlight path
# only (no Apple/DDC/monitor-focus helpers needed on this single-panel
# laptop), non-uniform step (1% at or below 5%, else 5%), and a flock
# anti-race guard on key repeat.
#
# Flicker-free deep dim: this panel's hardware PWM backlight flickers badly
# below roughly 25% duty cycle. So the hardware backlight never drops below
# FLOOR_PCT; anything dimmer is done in software via hyprsunset's gamma
# filter (the same backend `nightlight` uses). The percent reported in the
# OSD, and stored in the state file, is the user-facing level.
# Usage: bright [--no-osd] [+5%|5%-|+1%|1%-|N%]

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

FLOOR_PCT=25
STATE_FILE="${XDG_RUNTIME_DIR:-/tmp}/yuv-bright-ui"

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

# Hardware at or above the floor means software dimming is off, so the
# hardware percent *is* the UI percent. At the floor, the UI percent lives
# in the state file since the hardware value no longer tracks it.
ui_percent() {
  local hw="$1" saved
  if ((hw > FLOOR_PCT)); then
    printf '%s' "$hw"
    return
  fi
  saved="$(cat "$STATE_FILE" 2>/dev/null || true)"
  if [[ $saved =~ ^[0-9]+$ ]] && ((saved >= 1 && saved <= FLOOR_PCT)); then
    printf '%s' "$saved"
  else
    printf '%s' "$hw"
  fi
}

apply_gamma() {
  local gamma="$1"
  if ! pgrep -x hyprsunset >/dev/null; then
    ((gamma >= 100)) && return 0
    # 9>&- : do not hand the lock fd to this long-lived daemon. If hyprsunset
    # inherits it, it holds the lock for its whole lifetime and every later
    # `bright` invocation exits silently at the flock below.
    setsid hyprsunset >/dev/null 2>&1 9>&- &
    for _ in {1..10}; do
      sleep 0.1
      if hyprctl hyprsunset gamma "$gamma" >/dev/null 2>&1; then
        return 0
      fi
    done
    return 0
  fi
  hyprctl hyprsunset gamma "$gamma" >/dev/null 2>&1 || true
}

set_level() {
  local ui="$1" hw gamma
  ((ui < 1)) && ui=1
  ((ui > 100)) && ui=100

  hw=$ui
  ((hw < FLOOR_PCT)) && hw=$FLOOR_PCT
  brightnessctl -d "$device" set "${hw}%" >/dev/null

  if ((ui >= FLOOR_PCT)); then
    gamma=100
  else
    gamma=$((ui * 100 / FLOOR_PCT))
    ((gamma < 1)) && gamma=1
  fi
  apply_gamma "$gamma"

  printf '%s\n' "$ui" >"$STATE_FILE"
  ui_current=$ui
}

device="$(pick_device)"
[[ -n $device ]] || exit 1

if (($# == 0)); then
  ui_percent "$(backlight_pct "$device")"
  exit
fi

step="$1"

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/yuv-bright.lock"
flock -n 9 || exit 0

current="$(ui_percent "$(backlight_pct "$device")")"
[[ -n $current ]] || exit 1

case "$step" in
+5%)
  if ((current < 5)); then target=$((current + 1)); else target=$((current + 5)); fi
  ;;
5%-)
  if ((current <= 5)); then target=$((current - 1)); else target=$((current - 5)); fi
  ;;
+1%)
  target=$((current + 1))
  ;;
1%-)
  target=$((current - 1))
  ;;
*%)
  target="${step%\%}"
  [[ $target =~ ^[0-9]+$ ]] || exit 2
  ;;
*)
  echo "usage: bright [--no-osd] [+5%|5%-|+1%|1%-|N%]" >&2
  exit 2
  ;;
esac
((target > 100)) && target=100
((target < 1)) && target=1

set_level "$target"

if ((no_osd == 0)); then
  hyprctl notify 1 1200 "cccccc" "Brightness $ui_current%" >/dev/null 2>&1 || true
fi
