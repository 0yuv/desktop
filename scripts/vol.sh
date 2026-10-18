#!/usr/bin/env bash
# Adjust output volume with Hyprland OSD popup + tone.
# Ported from Omarchy's omarchy-audio-output-volume: NixOS adaptation
# uses wpctl on @DEFAULT_SINK@. Feedback is hyprctl notify + pw-play tone
# (no notify-send — routine volume changes stay out of notification history).
# Mute toggle is debounced 250ms.
# Usage: vol <raise|lower|mute-toggle|+N|-N>

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

action="${1:-}"

if [[ -z $action ]]; then
  echo "Usage: vol <raise|lower|mute-toggle|+N|-N>" >&2
  exit 1
fi

SINK="@DEFAULT_SINK@"

read_volume() {
  local out frac
  out="$(wpctl get-volume "$SINK" 2>/dev/null)" || return 1
  frac="$(awk '{print $2}' <<<"$out")"
  awk -v f="$frac" 'BEGIN{printf "%d", f*100+0.5}'
}

is_muted() {
  wpctl get-volume "$SINK" 2>/dev/null | grep -q MUTED
}

case "$action" in
raise) action="+5" ;;
lower) action="-5" ;;
esac

if [[ $action == "mute-toggle" ]]; then
  runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
  debounce_file="$runtime_dir/yuv-vol-mute-toggle.last"
  now=$(date +%s%3N)
  last=0
  [[ -r $debounce_file ]] && read -r last <"$debounce_file" || true
  if ((now - last < 250)); then
    exit 0
  fi
  printf '%s\n' "$now" >"$debounce_file"

  wpctl set-mute "$SINK" toggle
elif [[ $action =~ ^([+-])([0-9]+)$ ]]; then
  direction="${BASH_REMATCH[1]}"
  step="${BASH_REMATCH[2]}"

  current="$(read_volume)" || {
    echo "Could not read volume." >&2
    exit 1
  }

  if [[ $direction == "+" ]]; then
    next=$((current + step))
    ((next <= 100)) || next=100
  else
    next=$((current - step))
    ((next >= 0)) || next=0
  fi

  wpctl set-mute "$SINK" 0
  wpctl set-volume "$SINK" "${next}%"
else
  echo "Unknown volume action: $action" >&2
  exit 1
fi

pct="$(read_volume)"
if is_muted || ((pct == 0)); then
  icon=0
else
  icon=1
fi

# OSD popup (Hyprland-native, no notification history) + short tone.
hyprctl notify $icon 1200 "cccccc" "Volume $pct%" >/dev/null 2>&1 || true
SOUND="$HOME/.local/share/sounds/notif.wav"
if [[ -f $SOUND ]]; then
  pw-play "$SOUND" >/dev/null 2>&1 &
fi
