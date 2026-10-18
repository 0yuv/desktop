#!/usr/bin/env bash
# Toggle idle behavior (stay awake vs allow idle/lock).
# Ported from Omarchy's omarchy-toggle-idle: state file only; the caller
# (hypridle config / systemd) should check state via `idle-toggle status`.
# Usage: idle-toggle [toggle|stay-awake|allow-idle|status]

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

STATE_DIR="$HOME/.local/state/hypr/indicators"
STATE_FILE="$STATE_DIR/stay-awake"

stay_awake_enabled() {
  [[ -f $STATE_FILE ]]
}

print_idle_state() {
  if stay_awake_enabled; then
    printf 'disabled\n'
  else
    printf 'enabled\n'
  fi
}

apply_state() {
  case "$1" in
  stay-awake)
    mkdir -p "$STATE_DIR"
    touch "$STATE_FILE"
    ;;
  allow-idle)
    rm -f "$STATE_FILE"
    ;;
  esac
}

case "${1:-toggle}" in
toggle)
  if stay_awake_enabled; then
    apply_state allow-idle
  else
    apply_state stay-awake
  fi
  print_idle_state
  ;;
stay-awake | awake | on)
  apply_state stay-awake
  print_idle_state
  ;;
allow-idle | idle | off)
  apply_state allow-idle
  print_idle_state
  ;;
status | --status)
  if stay_awake_enabled; then
    printf 'stay-awake (idle disabled)\n'
  else
    printf 'allow-idle (idle enabled)\n'
  fi
  ;;
*)
  echo "Usage: idle-toggle [toggle|stay-awake|allow-idle|status]" >&2
  exit 1
  ;;
esac
