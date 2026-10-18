#!/usr/bin/env bash
# notif-preview: prints waybar JSON for custom/notif-preview from state file.
set -u
python3 - <<'EOF'
import json, os
state_f = os.path.expanduser("~/.cache/notif-state.json")
try:
    s = json.load(open(state_f))
except (OSError, ValueError):
    s = {"count": 0, "latest": "", "dnd": False}
count, latest = s.get("count", 0), s.get("latest", "")
dnd = s.get("dnd", False)
if count > 0:
    text = f"{latest[:26]} ({count})"
    tip = f"{count} notification(s), latest: {latest}"
    cls = "has-notifs"
else:
    text = "no notifications"
    tip = "No notifications"
    cls = "empty"
if dnd:
    text = "dnd " + text
    cls += " dnd"
print(json.dumps({"text": text, "tooltip": tip, "class": cls}))
EOF
