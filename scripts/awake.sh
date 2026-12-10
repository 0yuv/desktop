#!/usr/bin/env bash
# awake: keep the machine awake.
#
# One toggle for both halves of "stay on":
#   1. no idle action: no lock, no screen blank, no suspend
#      (hypridle's listeners skip while ~/.local/state/hypr/indicators/stay-awake exists)
#   2. a closed lid does not suspend
#      (a logind handle-lid-switch inhibitor, released on off)
#
# Usage: awake [toggle|on|off|resume|status|preview]

set -euo pipefail
export PATH="$HOME/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

STATE_DIR="$HOME/.local/state/hypr/indicators"
MARK="$STATE_DIR/stay-awake"
PIDF="$STATE_DIR/awake.pid"

inhibited() {
  [[ -f $PIDF ]] && kill -0 "$(cat "$PIDF")" 2>/dev/null
}

start_inhibitor() {
  mkdir -p "$STATE_DIR"
  if inhibited; then
    return 0
  fi
  rm -f "$PIDF"
  systemd-inhibit --what=handle-lid-switch \
    --who="desktop shell" \
    --why="Keep running with the lid closed" \
    --mode=block sleep infinity &
  local pid=$!
  printf '%s\n' "$pid" > "$PIDF"
  local i
  for i in 1 2 3 4 5; do
    if systemd-inhibit --list --no-pager 2>/dev/null | grep -q 'desktop shell'; then
      return 0
    fi
    sleep 0.1
  done
  rm -f "$PIDF"
  kill "$pid" 2>/dev/null || true
  echo "awake: lid inhibitor did not register" >&2
  return 1
}

stop_inhibitor() {
  if inhibited; then
    kill "$(cat "$PIDF")" 2>/dev/null || true
  fi
  rm -f "$PIDF"
}

turn_on() {
  mkdir -p "$STATE_DIR"
  touch "$MARK"
  start_inhibitor
}

turn_off() {
  rm -f "$MARK"
  stop_inhibitor
}

is_on() {
  [[ -f $MARK ]] && inhibited
}

poke_bar() {
  pkill -RTMIN+12 waybar 2>/dev/null || true
}

preview() {
  if is_on; then
    python3 -c 'import json; print(json.dumps({"text":"awake on","tooltip":"Screen stays on, no idle lock or suspend, lid close keeps running\nleft: allow idle","class":"on"}))'
  else
    python3 -c 'import json; print(json.dumps({"text":"awake off","tooltip":"Normal idle: locks at 5 min, screen off at 5.5, suspend at 10\nleft: keep awake","class":"off"}))'
  fi
}

case "${1:-toggle}" in
toggle)
  if is_on; then turn_off; else turn_on; fi
  poke_bar
  ;;
on | awake) turn_on; poke_bar ;;
resume)
  # Called at session start: re-arm only if the previous session left awake on.
  if [[ -f $MARK ]]; then turn_on; fi
  ;;
off | idle) turn_off; poke_bar ;;
status)
  if is_on; then echo "on"; else echo "off"; fi
  ;;
preview) preview ;;
*)
  echo "Usage: awake [toggle|on|off|resume|status|preview]" >&2
  exit 1
  ;;
esac
