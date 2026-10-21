#!/usr/bin/env bash
# Manages the virtual display streamed to the iPad (Moonlight client).
# Usage: ipad-display ensure|toggle|remove|status
set -euo pipefail

HYPRCTL=/run/current-system/sw/bin/hyprctl
PY=/run/current-system/sw/bin/python3
CONF="$HOME/.config/sunshine/sunshine.conf"
MODE="2360x1640@60"
SCALE="1.25"

headless_all_names() {
  "$HYPRCTL" monitors -j 2>/dev/null | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
names = [m["name"] for m in ms if m["name"].startswith("HEADLESS")]
print(" ".join(names))
'
}

headless_index() {
  # Numeric index of the headless output in Sunshine's Wayland monitor order
  # (Sunshine 2025.924 matches output_name by number, and HEADLESS-N names
  # shift every session, so resolve the stable index at runtime).
  "$HYPRCTL" monitors -j 2>/dev/null | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
names = [m["name"] for m in ms]
heads = [n for n in names if n.startswith("HEADLESS")]
print(names.index(heads[-1]) if heads else "")
'
}

headless_name() {
  "$HYPRCTL" monitors -j 2>/dev/null | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
names = [m["name"] for m in ms if m["name"].startswith("HEADLESS")]
print(names[-1] if names else "")
'
}

set_layout() {
  "$HYPRCTL" keyword monitor "eDP-1,preferred,auto,1.25" >/dev/null
  "$HYPRCTL" keyword monitor "$1,${MODE},auto,${SCALE}" >/dev/null
}

move_workspace() {
  # Dedicate workspace 5 to the iPad output (extended display, not mirror).
  # Workspace must exist before it can be moved, so create it first.
  # renameworkspace re-applies the SD label (it is runtime-only and lost on reboot).
  for _ in 1 2 3; do
    "$HYPRCTL" dispatch workspace 5 >/dev/null 2>&1 || true
    sleep 0.5
    "$HYPRCTL" dispatch moveworkspacetomonitor 5 "$1" >/dev/null 2>&1 || true
    sleep 0.5
    "$HYPRCTL" dispatch renameworkspace 5 SD >/dev/null 2>&1 || true
    if "$HYPRCTL" workspaces -j 2>/dev/null | "$PY" -c '
import json, sys
ws = json.load(sys.stdin)
w5 = [w for w in ws if w["id"] == 5]
raise SystemExit(0 if (w5 and w5[0]["monitor"] == "'"$1"'" and w5[0]["name"] == "SD") else 1)
'; then
      break
    fi
  done
  "$HYPRCTL" dispatch focusmonitor eDP-1 >/dev/null 2>&1 || true
}

sync_sunshine() {
  mkdir -p "$(dirname "$CONF")"
  if [[ ! -f "$CONF" ]]; then
    printf 'sunshine_name = yos\ncapture = wlr\noutput_name = %s\n' "$1" > "$CONF"
  elif grep -q '^output_name' "$CONF"; then
    sed -i -E "s|^output_name = .*|output_name = $1|" "$CONF"
  else
    printf 'output_name = %s\n' "$1" >> "$CONF"
  fi
  if systemctl --user is-active -q sunshine.service 2>/dev/null; then
    systemctl --user restart sunshine.service
  fi
}

cmd="${1:-ensure}"
case "$cmd" in
  ensure)
    # Guard against concurrent execution: both the Hyprland exec-once and
    # ipad-display.service call "ensure" at login, which would create
    # duplicate headless outputs.
    exec 9>"$HOME/.cache/ipad-display.lock"
    flock -n 9 || exit 0

    # Remove all headless outputs from prior sessions and create a fresh one.
    # Stale phantom outputs shift indices and widen the virtual desktop,
    # letting the cursor wander through invisible space.
    for stale in $(headless_all_names); do
      "$HYPRCTL" output remove "$stale" >/dev/null 2>&1 || true
    done
    sleep 0.5

    name="$(headless_name)"
    if [[ -z "$name" ]]; then
      "$HYPRCTL" output create headless >/dev/null
      sleep 1
      name="$(headless_name)"
    fi
    if [[ -z "$name" ]]; then
      echo "ipad-display: failed to create headless output" >&2
      exit 1
    fi
    set_layout "$name"
    move_workspace "$name"
    sync_sunshine "$(headless_index)"
    echo "ipad-display: $name (index $(headless_index)) ready at $MODE (right of laptop)"
    ;;
  remove)
    for stale in $(headless_all_names); do
      "$HYPRCTL" output remove "$stale" >/dev/null 2>&1 || true
    done
    echo "ipad-display: virtual display removed"
    ;;
  toggle)
    if [[ -n "$(headless_name)" ]]; then
      exec "$0" remove
    else
      exec "$0" ensure
    fi
    ;;
  status)
    "$HYPRCTL" monitors
    ;;
esac
