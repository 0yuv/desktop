#!/usr/bin/env bash
# lid-keep: keep the machine running with the lid closed, so background agent
# sessions survive. Holds a logind handle-lid-switch inhibitor while enabled;
# releasing it restores normal lid behavior (suspend per logind policy).
# Usage: lid-keep [toggle|on|off|status|preview]

set -euo pipefail
export PATH="$HOME/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

STATE_DIR="$HOME/.local/state/hypr/indicators"
PIDF="$STATE_DIR/lid-keep.pid"

running() {
  [[ -f $PIDF ]] && kill -0 "$(cat "$PIDF")" 2>/dev/null
}

turn_on() {
  mkdir -p "$STATE_DIR"
  if running; then
    return 0
  fi
  rm -f "$PIDF"
  systemd-inhibit --what=handle-lid-switch \
    --who="desktop shell" \
    --why="Keep running with the lid closed" \
    --mode=block sleep infinity &
  local pid=$!
  printf '%s\n' "$pid" > "$PIDF"
  # The inhibitor registers immediately; confirm it took effect.
  local i
  for i in 1 2 3 4 5; do
    if systemd-inhibit --list --no-pager 2>/dev/null | grep -q 'desktop shell'; then
      return 0
    fi
    sleep 0.1
  done
  rm -f "$PIDF"
  kill "$pid" 2>/dev/null || true
  echo "lid-keep: inhibitor did not register" >&2
  return 1
}

turn_off() {
  if running; then
    kill "$(cat "$PIDF")" 2>/dev/null || true
  fi
  rm -f "$PIDF"
}

poke_bar() {
  pkill -RTMIN+12 waybar 2>/dev/null || true
}

preview() {
  if running; then
    python3 -c 'import json; print(json.dumps({"text":"awake on","tooltip":"Stays on with the lid closed — background sessions continue\nleft: allow lid close","class":"on"}))'
  else
    python3 -c 'import json; print(json.dumps({"text":"awake off","tooltip":"Normal lid behavior (suspend on close)\nleft: stay on with the lid closed","class":"off"}))'
  fi
}

case "${1:-toggle}" in
toggle)
  if running; then turn_off; else turn_on; fi
  poke_bar
  ;;
on | stay-awake) turn_on; poke_bar ;;
off | allow-idle) turn_off; poke_bar ;;
status)
  if running; then echo "on"; else echo "off"; fi
  ;;
preview) preview ;;
*)
  echo "Usage: lid-keep [toggle|on|off|status|preview]" >&2
  exit 1
  ;;
esac
