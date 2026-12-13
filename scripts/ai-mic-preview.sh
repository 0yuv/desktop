#!/usr/bin/env bash
# ai-mic-preview: waybar JSON for custom/ai-mic. Click toggles, right-click cycles mode.
set -u
python3 - <<'EOF'
import json, os
cfg = os.path.expanduser("~/.config/ai-mic/modes.json")
st = os.path.expanduser("~/.cache/ai-mic-state.json")
try:
    modes = json.load(open(cfg))
except (OSError, ValueError):
    modes = {}
try:
    s = json.load(open(st))
except (OSError, ValueError):
    s = {"mode": "stt", "recording": False, "always_on": False}
mode = s.get("mode", "stt")
rec = s.get("recording", False)
ao = s.get("always_on", False)
label = modes.get(mode, {}).get("label", mode)
live = ""
if rec:
    try:
        live = open(os.path.expanduser("~/.cache/ai-mic-live.txt")).read().strip()
    except OSError:
        live = ""
text = ("rec " if rec else "") + label + (" +" if ao else "") + (" •" if live else "")
tip = f"ai-mic: {mode} ({modes.get(mode, {}).get('desc', '')})\nleft: toggle  right: switch mode\nrecording={rec} always_on={ao}"
if live:
    tip += "\nlive: " + live[-240:]
cls = "recording" if rec else "idle"
if ao:
    cls += " always-on"
if not modes.get(mode, {}).get("enabled", True):
    cls += " disabled"
print(json.dumps({"text": text, "tooltip": tip, "class": cls}))
EOF
