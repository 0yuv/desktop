#!/usr/bin/env bash
# Manages the virtual display streamed to the iPad (Moonlight client).
# Usage: ipad-display ensure|toggle|remove|status
#
# Layout: [SD | 1 2 3 4 5 ...]
#   SD      named workspace, lives on the HEADLESS output (iPad, right)
#   1..N    numeric workspaces, live on the laptop panel (right)
#
# SD is a *named* workspace on purpose: named workspaces receive negative IDs,
# so Waybar's "sort-by": "id" renders SD before workspace 1, and numeric 5
# stays free for normal auto-generation.
set -euo pipefail

# exec-once and the systemd unit can both call ensure at login. Serialize them
# so two concurrent runs cannot each create a HEADLESS output.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/ipad-display.lock"
/run/current-system/sw/bin/flock -n 9 || exit 0

HYPRCTL=/run/current-system/sw/bin/hyprctl
PY=/run/current-system/sw/bin/python3
SS=/run/current-system/sw/bin/ss
CONF="$HOME/.config/sunshine/sunshine.conf"
# 1920x1200@60 keeps the iPad usable while cutting compositor/encode load ~40%.
MODE="1920x1200@60"
LAPTOP_SCALE_FALLBACK="1.25"

monitor_list() {
  "$HYPRCTL" monitors -j 2>/dev/null
}

headless_all_names() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
names = [m["name"] for m in ms if m["name"].startswith("HEADLESS")]
print(" ".join(names))
'
}

headless_name() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
names = [m["name"] for m in ms if m["name"].startswith("HEADLESS")]
print(names[-1] if names else "")
'
}

headless_index() {
  # Numeric index of the headless output in Sunshine's Wayland monitor order
  # (Sunshine 2025.924 matches output_name by number, and HEADLESS-N names
  # shift every session, so resolve the stable index at runtime).
  monitor_list | "$PY" -c '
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

laptop_name() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
names = [m["name"] for m in ms if not m["name"].startswith("HEADLESS")]
print(names[0] if names else "eDP-1")
'
}

laptop_scale() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
laptop = next((m for m in ms if not m["name"].startswith("HEADLESS")), None)
print(laptop["scale"] if laptop else "")
'
}

focused_monitor() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
focused = next((m for m in ms if m.get("focused")), None)
print(focused["name"] if focused else "")
'
}

layout_signature() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
for m in sorted(ms, key=lambda m: m["name"]):
    print("{},{},{},{},{},{}".format(
        m["name"], m["x"], m["y"], m["scale"], m["width"], m["height"]))
'
}

set_layout() {
  # Laptop first at auto, then iPad auto-right of it. auto-right keeps the iPad
  # physically right of the laptop without hardcoding pixel offsets. The iPad
  # uses the laptop's current scale so UI elements match the main screen.
  local ipad="$1"
  local laptop laptop_scale before after
  laptop="$(laptop_name)"
  laptop_scale="$(laptop_scale)"
  [[ -n "$laptop_scale" ]] || laptop_scale="$LAPTOP_SCALE_FALLBACK"
  before="$(layout_signature)"
  "$HYPRCTL" keyword monitor "${laptop},preferred,auto,${laptop_scale}" >/dev/null
  "$HYPRCTL" keyword monitor "${ipad},${MODE},auto-right,${laptop_scale}" >/dev/null
  after="$(layout_signature)"
  if [[ "$before" != "$after" ]]; then
    LAYOUT_CHANGED=1
  fi
}

migrate_legacy_sd() {
  # Older setup renamed numeric workspace 5 to "SD", which leaves it at id 5
  # and sorts it last. Rename it back to "5" so it becomes a normal workspace;
  # the real named SD is created separately with a negative id.
  local legacy_id
  legacy_id="$("$HYPRCTL" workspaces -j 2>/dev/null | "$PY" -c '
import json, sys
try:
    ws = json.load(sys.stdin)
except Exception:
    raise SystemExit
legacy = [w["id"] for w in ws if w["name"] == "SD" and w["id"] > 0]
print(legacy[0] if legacy else "")
')"
  if [[ -n "$legacy_id" ]]; then
    "$HYPRCTL" dispatch renameworkspace "$legacy_id" "$legacy_id" >/dev/null 2>&1 || true
  fi
}

ensure_sd_workspace() {
  # Make SD exist, then pin it to the iPad output. Workspace must exist before
  # it can be moved, so create/focus it first.
  local ipad="$1"
  "$HYPRCTL" dispatch focusmonitor "$ipad" >/dev/null 2>&1 || true
  "$HYPRCTL" dispatch workspace name:SD >/dev/null 2>&1 || true
  "$HYPRCTL" dispatch moveworkspacetomonitor name:SD "$ipad" >/dev/null 2>&1 || true
}

normalize_workspaces() {
  # The iPad output gets SD and nothing else. Move every other (non-special)
  # workspace back to the laptop so a previous session cannot leave numeric
  # workspaces stranded on the headless output.
  local laptop
  laptop="$(laptop_name)"
  "$HYPRCTL" workspaces -j 2>/dev/null | "$PY" -c '
import json, sys
try:
    ws = json.load(sys.stdin)
except Exception:
    raise SystemExit
for w in ws:
    name = w.get("name", "")
    if name == "SD" or name.startswith("special:"):
        continue
    print(w["id"], name, sep="\t")
' | while IFS=$'\t' read -r wid wname; do
    [[ -z "$wid" ]] && continue
    "$HYPRCTL" dispatch moveworkspacetomonitor "$wid" "$laptop" >/dev/null 2>&1 || true
  done
}

sync_sunshine() {
  local changed=0
  mkdir -p "$(dirname "$CONF")"
  if [[ ! -f "$CONF" ]]; then
    printf 'sunshine_name = yos\ncapture = wlr\noutput_name = %s\n' "$1" > "$CONF"
    changed=1
  elif grep -q '^output_name' "$CONF"; then
    if ! grep -qx "output_name = $1" "$CONF"; then
      sed -i -E "s|^output_name = .*|output_name = $1|" "$CONF"
      changed=1
    fi
  else
    printf 'output_name = %s\n' "$1" >> "$CONF"
    changed=1
  fi
  if [[ "$changed" == 1 ]] && systemctl --user is-active -q sunshine.service 2>/dev/null; then
    # Never interrupt an active Moonlight stream just to refresh config.
    if "$SS" -Htn state established 2>/dev/null | grep -qE ':(47984|47989|48010)[[:space:]]'; then
      return 0
    fi
    systemctl --user restart sunshine.service
  fi
}

print_layout() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
for m in ms:
    ws = m.get("activeWorkspace", {})
    print("  {}: {}x{} at {},{} scale {} active={} focused={}".format(
        m["name"], m["width"], m["height"], m["x"], m["y"], m["scale"],
        ws.get("name", "?"), m.get("focused")))
'
}

cmd="${1:-ensure}"
case "$cmd" in
  ensure)
    # Remove stale headless outputs from prior sessions (keep only the last).
    # A phantom HEADLESS output shifts the live one's index and widens the
    # virtual desktop, letting the cursor wander through invisible space.
    last_head="$(headless_name)"
    if [[ -n "$last_head" ]]; then
      for stale in $(headless_all_names); do
        [[ "$stale" == "$last_head" ]] && continue
        "$HYPRCTL" output remove "$stale" >/dev/null 2>&1 || true
      done
      sleep 0.5
    fi

    before_focus="$(focused_monitor)"

    created=0
    name="$(headless_name)"
    if [[ -z "$name" ]]; then
      "$HYPRCTL" output create headless >/dev/null
      created=1
      sleep 1
      name="$(headless_name)"
    fi
    if [[ -z "$name" ]]; then
      echo "ipad-display: failed to create headless output" >&2
      exit 1
    fi

    LAYOUT_CHANGED=0
    set_layout "$name"
    migrate_legacy_sd
    ensure_sd_workspace "$name"
    normalize_workspaces

    # SD must be the active workspace on the iPad after cleanup.
    "$HYPRCTL" dispatch focusmonitor "$name" >/dev/null 2>&1 || true
    "$HYPRCTL" dispatch workspace name:SD >/dev/null 2>&1 || true
    "$HYPRCTL" dispatch moveworkspacetomonitor name:SD "$name" >/dev/null 2>&1 || true

    # Restore the user's focus unless they were already on the iPad.
    if [[ "$before_focus" != "$name" ]]; then
      "$HYPRCTL" dispatch focusmonitor "$(laptop_name)" >/dev/null 2>&1 || true
    fi

    sync_sunshine "$(headless_index)"

    # Waybar builds a bar for outputs that exist at startup. A headless output
    # created later (or re-scaled/repositioned) gets an empty bar, so restart
    # both bars once when the output or layout actually changes.
    if [[ "$created" == 1 || "${LAYOUT_CHANGED:-0}" == 1 ]]; then
      for bar in waybar-top.service waybar-bottom.service; do
        if systemctl --user is-active -q "$bar" 2>/dev/null; then
          systemctl --user restart "$bar" >/dev/null 2>&1 || true
        fi
      done
    fi

    echo "ipad-display: $name (index $(headless_index)) ready at $MODE (iPad right at $(laptop_scale)x)"
    print_layout
    ;;
  remove)
    for stale in $(headless_all_names); do
      "$HYPRCTL" output remove "$stale" >/dev/null 2>&1 || true
    done
    sleep 0.3
    "$HYPRCTL" dispatch focusmonitor "$(laptop_name)" >/dev/null 2>&1 || true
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
    echo
    "$HYPRCTL" workspaces -j
    ;;
  *)
    echo "usage: ipad-display ensure|toggle|remove|status" >&2
    exit 2
    ;;
esac
