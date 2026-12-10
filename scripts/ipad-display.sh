#!/usr/bin/env bash
# Manages the virtual display streamed to the iPad (Moonlight client).
#
# Modes:
#   extended   iPad is a second display. HEADLESS-N sits right of the laptop
#              panel and owns the named SD workspace (default at login).
#   mirror     no virtual output. Sunshine captures the laptop panel itself, so
#              the iPad shows a live mirror of the laptop screen and taps land
#              where you tap.
#   ipad-only  the virtual output is the only screen: the laptop panel is
#              disabled and every workspace moves to the iPad.
#
# Usage: ipad-display [command] [--force] [--json] [--short]
#   extended | ensure     extended layout (idempotent, login default)
#   mirror   | remove     mirror layout (no virtual output)
#   ipad-only             iPad as the only display
#   toggle                extended <-> mirror; ipad-only -> extended
#   toggle-mode           same as toggle
#   repair                re-apply the mode recorded in the state file
#   mode [--short]        print the detected mode (ext|mir|only|unk)
#   status [--json]       layout details, or machine-readable JSON
#
# Layout (extended): [SD | 1 2 3 4 5 ...]
#   SD      named workspace, lives on the HEADLESS output (iPad, right)
#   1..N    numeric workspaces, live on the laptop panel (left)
#
# SD is a *named* workspace on purpose: named workspaces receive negative IDs,
# so Waybar's "sort-by": "id" renders SD before workspace 1, and numeric 5
# stays free for normal auto-generation.
#
# Sunshine reads output_name when a stream starts, but only parses the config
# file at startup, so a mode change rewrites output_name and restarts
# sunshine.service. A live Moonlight stream is never interrupted unless
# --force is passed: without it the whole change aborts (exit 3) before the
# layout moves, so the desktop and Sunshine can never disagree.
set -euo pipefail

HYPRCTL=/run/current-system/sw/bin/hyprctl
PY=/run/current-system/sw/bin/python3
SS=/run/current-system/sw/bin/ss
SYSTEMCTL=/run/current-system/sw/bin/systemctl
CONF="$HOME/.config/sunshine/sunshine.conf"
# Stream resolution of the virtual iPad display. Sunshine's Wayland (wlr)
# backend encodes at the captured monitor's mode, so this IS the encoded
# resolution -- not just the desktop size. 1920x1330 keeps the iPad's
# 2360x1640 (1.439:1) aspect at ~34% fewer pixels, which is the single biggest
# latency win on the Radeon 610M. Height is a multiple of 10 so Hyprland can
# keep the 1.25 scale (logical 1536x1064, matching the laptop's UI scale).
# Keep this literal MODE="WxH@fps" form: hypr-config-reload.py parses it.
# For native/sharp edit to 2360x1640@60; for fastest to 1600x1110@60.
MODE="1920x1330@60"
LAPTOP_SCALE_FALLBACK="1.25"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/ipad-display"
STATE_FILE="$STATE_DIR/state.json"

FORCE=0
JSON=0
SHORT=0
cmd=""
for arg in "$@"; do
  case "$arg" in
    --force) FORCE=1 ;;
    --json) JSON=1 ;;
    --short) SHORT=1 ;;
    -*) echo "ipad-display: unknown option $arg" >&2; exit 2 ;;
    *) [[ -z "$cmd" ]] && cmd="$arg" ;;
  esac
done
cmd="${cmd:-ensure}"

# exec-once and the systemd unit can both call ensure at login. Serialize the
# mutating commands so two concurrent runs cannot each create a HEADLESS
# output. Read-only commands (mode, status) stay lock-free.
case "$cmd" in
  mode|status) ;;
  *)
    exec 9>"${XDG_RUNTIME_DIR:-/tmp}/ipad-display.lock"
    /run/current-system/sw/bin/flock -n 9 || { echo "ipad-display: busy" >&2; exit 0; }
    ;;
esac

monitor_list() {
  "$HYPRCTL" monitors -j 2>/dev/null || true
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

laptop_index() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
for i, m in enumerate(ms):
    if not m["name"].startswith("HEADLESS"):
        print(i)
        break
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

laptop_disabled() {
  # Hyprland drops a disabled output from `monitors -j` entirely, so "no
  # non-headless monitor" means the laptop panel is hidden (ipad-only).
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
laptop = next((m for m in ms if not m["name"].startswith("HEADLESS")), None)
print("1" if laptop is None or laptop.get("disabled") else "0")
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
    print("{},{},{},{},{},{},{}".format(
        m["name"], m["x"], m["y"], m["scale"], m["width"], m["height"],
        m.get("disabled", False)))
'
}

sunshine_active() {
  "$SYSTEMCTL" --user is-active -q sunshine.service 2>/dev/null
}

client_connected() {
  "$SS" -Htn state established 2>/dev/null | grep -qE ':(47984|47989|48010)[[:space:]]'
}

output_name_matches() {
  grep -qx "output_name = $1" "$CONF" 2>/dev/null
}

desired_mode() {
  "$PY" - "$STATE_FILE" <<'PY'
import json, sys
try:
    with open(sys.argv[1]) as fh:
        print(json.load(fh).get("mode", "extended"))
except Exception:
    print("extended")
PY
}

saved_laptop_scale() {
  "$PY" - "$STATE_FILE" <<'PY'
import json, sys
try:
    with open(sys.argv[1]) as fh:
        print(json.load(fh).get("laptop", {}).get("scale", ""))
except Exception:
    print("")
PY
}

save_state() {
  local mode="$1" laptop scale saved tmp
  laptop="$(laptop_name)"
  [[ -n "$laptop" ]] || laptop="eDP-1"
  scale="$(laptop_scale)"
  if [[ -z "$scale" ]]; then
    # ipad-only hides the panel, so keep the scale recorded before the switch.
    saved="$(saved_laptop_scale)"
    [[ -n "$saved" ]] && scale="$saved"
  fi
  [[ -n "$scale" ]] || scale="$LAPTOP_SCALE_FALLBACK"
  mkdir -p "$STATE_DIR"
  tmp="$STATE_FILE.tmp.$$"
  "$PY" - "$mode" "$laptop" "$scale" > "$tmp" <<'PY'
import json, sys, time
mode, name, scale = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    scale = float(scale)
except ValueError:
    scale = 1.25
print(json.dumps({
    "mode": mode,
    "laptop": {"name": name, "scale": scale},
    "ts": int(time.time()),
}))
PY
  mv "$tmp" "$STATE_FILE"
}

detect_mode() {
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    print("unknown")
    raise SystemExit
if not ms:
    print("unknown")
    raise SystemExit
heads = [m for m in ms if m["name"].startswith("HEADLESS")]
laptop = next((m for m in ms if not m["name"].startswith("HEADLESS")), None)
if laptop is None or laptop.get("disabled"):
    print("ipad-only" if heads else "unknown")
elif heads:
    print("extended")
else:
    print("mirror")
'
}

status_json() {
  local detected desired
  detected="$(detect_mode)"
  desired="$(desired_mode)"
  MODE_DETECTED="$detected" MODE_DESIRED="$desired" \
  HYPRCTL="$HYPRCTL" SS="$SS" SYSTEMCTL="$SYSTEMCTL" CONF="$CONF" \
  STATE_FILE="$STATE_FILE" "$PY" <<'PY'
import json, os, re, subprocess, time

def run(args, timeout=3.0):
    try:
        return subprocess.run(args, capture_output=True, text=True,
                              timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return None

def as_json(args, timeout=3.0):
    result = run(args, timeout)
    if result is None or result.returncode != 0:
        return None
    try:
        return json.loads(result.stdout)
    except json.JSONDecodeError:
        return None

hyprctl = os.environ["HYPRCTL"]
conf = os.environ["CONF"]
state_file = os.environ["STATE_FILE"]
detected = os.environ.get("MODE_DETECTED") or "unknown"
desired = os.environ.get("MODE_DESIRED") or "extended"

monitors = as_json([hyprctl, "monitors", "-j"]) or []
workspaces = as_json([hyprctl, "workspaces", "-j"]) or []

heads = [m for m in monitors if m["name"].startswith("HEADLESS")]
laptop = next((m for m in monitors
               if not m["name"].startswith("HEADLESS")), None)
head = heads[-1] if heads else None

state = None
try:
    with open(state_file) as fh:
        state = json.load(fh)
except (OSError, json.JSONDecodeError):
    pass

def slim(m):
    if m is None:
        return None
    return {
        "name": m.get("name"),
        "width": m.get("width"),
        "height": m.get("height"),
        "scale": m.get("scale"),
        "x": m.get("x"),
        "y": m.get("y"),
        "focused": bool(m.get("focused")),
        "disabled": bool(m.get("disabled")),
        "mirrorOf": m.get("mirrorOf", "none"),
        "activeWorkspace": (m.get("activeWorkspace") or {}).get("name"),
    }

names = [m["name"] for m in monitors]
headless_index = names.index(head["name"]) if head else None
laptop_index = names.index(laptop["name"]) if laptop else None

sd_ws = next((w for w in workspaces if w.get("name") == "SD"), None)
laptop_name = laptop["name"] if laptop else None

output_name = None
try:
    with open(conf) as fh:
        for line in fh:
            match = re.match(r"\s*output_name\s*=\s*(\S+)", line)
            if match:
                output_name = match.group(1)
except OSError:
    pass

expected = headless_index if head else laptop_index
active = run([os.environ["SYSTEMCTL"], "--user", "is-active",
              "sunshine.service"], 3.0)
enabled = run([os.environ["SYSTEMCTL"], "--user", "is-enabled",
               "sunshine.service"], 3.0)
conn = run([os.environ["SS"], "-Htn", "state", "established"], 3.0)
client_connected = bool(conn and conn.returncode == 0 and re.search(
    r":(47984|47989|48010)\s", conn.stdout or ""))

# ipad-only hides the laptop from `monitors -j`; report the saved panel so the
# TUI can still show what will come back.
if laptop is not None:
    laptop_out = {"name": laptop["name"], "index": laptop_index,
                  "width": laptop.get("width"), "height": laptop.get("height"),
                  "scale": laptop.get("scale"),
                  "disabled": bool(laptop.get("disabled"))}
elif state and state.get("laptop"):
    saved = state["laptop"]
    laptop_out = {"name": saved.get("name", "eDP-1"), "index": None,
                  "width": None, "height": None,
                  "scale": saved.get("scale"), "disabled": True}
else:
    laptop_out = None

print(json.dumps({
    "mode": detected,
    "desired": desired,
    "hyprland": bool(monitors),
    "monitors": [slim(m) for m in monitors],
    "headless": ({"name": head["name"], "index": headless_index,
                  "width": head.get("width"), "height": head.get("height"),
                  "scale": head.get("scale")}
                 if head else None),
    "laptop": laptop_out,
    "sd": {
        "exists": sd_ws is not None,
        "monitor": (sd_ws or {}).get("monitor"),
        "on_laptop": bool(sd_ws and sd_ws.get("monitor") == laptop_name),
    },
    "sunshine": {
        "active": bool(active and active.stdout.strip() == "active"),
        "enabled": bool(enabled and enabled.stdout.strip() == "enabled"),
        "output_name": output_name,
        "expected": (str(expected) if expected is not None else None),
        "drift": (output_name != str(expected) if expected is not None else None),
        "client_connected": client_connected,
    },
    "state": state,
    "ts": int(time.time()),
}))
PY
}

set_layout() {
  # Laptop pinned to the origin first, then iPad auto-right of it. auto-right
  # keeps the iPad physically right of the laptop without hardcoding pixel
  # offsets. The origin is explicit on purpose: a panel that was disabled by
  # ipad-only is re-appended to Hyprland's monitor list and would otherwise be
  # auto-placed to the right of the headless output, inverting the layout.
  local ipad="$1"
  local laptop laptop_scale before after
  laptop="$(laptop_name)"
  laptop_scale="$(laptop_scale)"
  [[ -n "$laptop_scale" ]] || laptop_scale="$LAPTOP_SCALE_FALLBACK"
  before="$(layout_signature)"
  "$HYPRCTL" keyword monitor "${laptop},preferred,0x0,${laptop_scale}" >/dev/null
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

move_all_workspaces_to() {
  local target="$1"
  "$HYPRCTL" workspaces -j 2>/dev/null | "$PY" -c '
import json, sys
try:
    ws = json.load(sys.stdin)
except Exception:
    raise SystemExit
for w in ws:
    name = w.get("name", "")
    if name.startswith("special:"):
        continue
    print(w["id"], name, sep="\t")
' | while IFS=$'\t' read -r wid wname; do
    [[ -z "$wid" ]] && continue
    "$HYPRCTL" dispatch moveworkspacetomonitor "$wid" "$target" >/dev/null 2>&1 || true
  done
}

enable_laptop() {
  local laptop scale
  laptop="$(laptop_name)"
  [[ -n "$laptop" ]] || laptop="eDP-1"
  scale="$(saved_laptop_scale)"
  [[ -n "$scale" ]] || scale="$(laptop_scale)"
  [[ -n "$scale" ]] || scale="$LAPTOP_SCALE_FALLBACK"
  "$HYPRCTL" keyword monitor "${laptop},preferred,0x0,${scale}" >/dev/null 2>&1 || true
  sleep 0.3
}

reload_config() {
  # A reload drops every runtime monitor keyword, including the "disable" rule
  # used by ipad-only. The caller re-applies the mode right after, which gives
  # every output an explicit layout again.
  "$HYPRCTL" reload >/dev/null 2>&1 || true
  sleep 0.5
}

sync_sunshine() {
  # Point Sunshine at the output index that belongs to the current mode.
  # `restart` forces a restart even when the index string is unchanged: the
  # index is positional, so removing the headless can turn "0 = headless" into
  # "0 = laptop" without the number moving.
  local idx="$1" restart="${2:-0}" changed=0
  SUNSHINE_NOTE="output_name=${idx} (unchanged)"
  mkdir -p "$(dirname "$CONF")"
  if [[ ! -f "$CONF" ]]; then
    printf 'sunshine_name = $(hostname)\ncapture = wlr\noutput_name = %s\n' "$idx" > "$CONF"
    changed=1
  elif grep -q '^output_name' "$CONF"; then
    if ! grep -qx "output_name = $idx" "$CONF"; then
      sed -i -E "s|^output_name = .*|output_name = $idx|" "$CONF"
      changed=1
    fi
  else
    printf 'output_name = %s\n' "$idx" >> "$CONF"
    changed=1
  fi
  if [[ "$changed" == 1 || "$restart" == 1 ]]; then
    if sunshine_active; then
      "$SYSTEMCTL" --user restart sunshine.service
      SUNSHINE_NOTE="output_name=${idx} (sunshine restarted)"
    else
      SUNSHINE_NOTE="output_name=${idx} (sunshine inactive)"
    fi
  fi
}

precheck_sunshine() {
  # idx = the index Sunshine must capture after this change; restart = 1 when
  # the change needs Sunshine restarted even if the index string matches.
  # Abort before the layout moves when that would kill a live stream.
  local idx="$1" restart="${2:-0}"
  if ! sunshine_active; then
    return 0
  fi
  if [[ "$restart" != 1 ]] && output_name_matches "$idx"; then
    return 0
  fi
  if client_connected && [[ "$FORCE" != 1 ]]; then
    echo "ipad-display: a Moonlight client is connected; switching will disconnect it. Re-run with --force." >&2
    exit 3
  fi
}

needs_restart() {
  # A mode change always restarts Sunshine; record drift also does.
  local mode="$1" idx="$2"
  if [[ "$(desired_mode)" != "$mode" ]] || ! output_name_matches "$idx"; then
    echo 1
  else
    echo 0
  fi
}

predicted_headless_index() {
  # A new headless output is appended after every monitor that already exists.
  local name
  name="$(headless_name)"
  if [[ -n "$name" ]]; then
    headless_index
  else
    monitor_list | "$PY" -c 'import json,sys
try:
    print(len(json.load(sys.stdin)))
except Exception:
    print(1)'
  fi
}

post_disable_headless_index() {
  # ipad-only hides the laptop, and a hidden output is not enumerated, so the
  # headless index drops by one once the panel is disabled.
  monitor_list | "$PY" -c '
import json, sys
try:
    ms = json.load(sys.stdin)
except Exception:
    raise SystemExit
laptop = next((m for m in ms if not m["name"].startswith("HEADLESS")), None)
rest = [m for m in ms if m is not laptop]
heads = [m for m in rest if m["name"].startswith("HEADLESS")]
print(rest.index(heads[-1]) if heads else "")
'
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
    print("  {}: {}x{} at {},{} scale {} active={} focused={} disabled={}".format(
        m["name"], m["width"], m["height"], m["x"], m["y"], m["scale"],
        ws.get("name", "?"), m.get("focused"), m.get("disabled", False)))
'
}

ensure_layout() {
  # Create/resize the virtual output and give it back the SD workspace.
  local last_head before_focus created name stale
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

  # Waybar builds a bar for outputs that exist at startup. A headless output
  # created later (or re-scaled/repositioned) gets an empty bar, so restart
  # both bars once when the output or layout actually changes.
  if [[ "$created" == 1 || "${LAYOUT_CHANGED:-0}" == 1 ]]; then
    for bar in waybar-top.service waybar-bottom.service; do
      if "$SYSTEMCTL" --user is-active -q "$bar" 2>/dev/null; then
        "$SYSTEMCTL" --user restart "$bar" >/dev/null 2>&1 || true
      fi
    done
  fi
}

do_extended() {
  local name idx restart
  if [[ "$(laptop_disabled)" == "1" ]]; then
    enable_laptop
  fi

  idx="$(predicted_headless_index)"
  restart="$(needs_restart extended "$idx")"
  precheck_sunshine "$idx" "$restart"

  ensure_layout
  name="$(headless_name)"
  idx="$(headless_index)"
  sync_sunshine "$idx" "$restart"
  save_state extended

  echo "ipad-display: extended - $name (index $idx) at $MODE, iPad right at $(laptop_scale)x; $SUNSHINE_NOTE"
  print_layout
}

post_remove_laptop_index() {
  # mirror removes every headless output, and the laptop is by definition the
  # first non-headless output, so after the removal it enumerates at index 0.
  echo 0
}

do_mirror() {
  local laptop idx restart stale
  laptop="$(laptop_name)"
  idx="$(post_remove_laptop_index)"
  restart="$(needs_restart mirror "$idx")"
  precheck_sunshine "$idx" "$restart"

  if [[ "$(laptop_disabled)" == "1" ]]; then
    enable_laptop
    laptop="$(laptop_name)"
  fi

  # Keep SD's windows reachable: the workspace follows to the laptop, and the
  # windows travel with it.
  "$HYPRCTL" dispatch moveworkspacetomonitor name:SD "$laptop" >/dev/null 2>&1 || true
  for stale in $(headless_all_names); do
    "$HYPRCTL" output remove "$stale" >/dev/null 2>&1 || true
  done
  sleep 0.3
  "$HYPRCTL" dispatch focusmonitor "$laptop" >/dev/null 2>&1 || true

  idx="$(laptop_index)"
  [[ -n "$idx" ]] || idx=0
  sync_sunshine "$idx" "$restart"
  save_state mirror

  echo "ipad-display: mirror - Sunshine captures $laptop (index $idx); $SUNSHINE_NOTE"
  print_layout
}

do_ipad_only() {
  local name idx laptop restart
  idx="$(post_disable_headless_index)"
  restart="$(needs_restart ipad-only "$idx")"
  precheck_sunshine "$idx" "$restart"

  if [[ "$(laptop_disabled)" == "1" ]]; then
    enable_laptop
  fi

  ensure_layout
  name="$(headless_name)"

  # Snapshot the laptop scale before it stops reporting a usable value.
  save_state ipad-only

  move_all_workspaces_to "$name"
  laptop="$(laptop_name)"
  "$HYPRCTL" keyword monitor "${laptop},disable" >/dev/null 2>&1 || true
  sleep 0.3
  "$HYPRCTL" dispatch focusmonitor "$name" >/dev/null 2>&1 || true

  idx="$(headless_index)"
  sync_sunshine "$idx" "$restart"
  save_state ipad-only

  echo "ipad-display: ipad-only - $name (index $idx), $laptop disabled; $SUNSHINE_NOTE"
  print_layout
}

do_repair() {
  local mode
  mode="$(desired_mode)"
  case "$mode" in
    mirror) do_mirror ;;
    ipad-only) do_ipad_only ;;
    *) do_extended ;;
  esac
}

case "$cmd" in
  ensure|extended)
    do_extended
    ;;
  mirror|remove)
    do_mirror
    ;;
  ipad-only|ipad_only)
    do_ipad_only
    ;;
  toggle|toggle-mode)
    case "$(detect_mode)" in
      extended)
        do_mirror
        ;;
      ipad-only)
        # A plain reload clears the runtime "disable" rule; do_extended then
        # re-applies an explicit layout for every output.
        reload_config
        do_extended
        ;;
      *)
        do_extended
        ;;
    esac
    ;;
  repair)
    do_repair
    ;;
  mode)
    if [[ "$SHORT" == 1 ]]; then
      case "$(detect_mode)" in
        extended) echo "ext" ;;
        mirror) echo "mir" ;;
        ipad-only) echo "only" ;;
        *) echo "unk" ;;
      esac
    else
      detect_mode
    fi
    ;;
  status)
    if [[ "$JSON" == 1 ]]; then
      status_json
    else
      "$HYPRCTL" monitors
      echo
      "$HYPRCTL" workspaces -j
    fi
    ;;
  *)
    echo "usage: ipad-display extended|mirror|ipad-only|toggle|repair|mode|status [--force] [--json] [--short]" >&2
    exit 2
    ;;
esac
