#!/usr/bin/env bash
# notif-refresh-state: recompute ~/.cache/notif-state.json from active queue + poke waybar.
set -u
python3 - "$HOME/.cache/notifs.json" "$HOME/.cache/notif-state.json" "$HOME/.cache/notif-dnd" <<'EOF'
import json, os, sys
active_f, state_f, dnd_f = sys.argv[1:3] + [sys.argv[3]]
try:
    active = json.load(open(active_f))
except (OSError, ValueError):
    active = []
latest = active[-1] if active else None
state = {"count": len(active),
         "latest": (latest["summary"] if latest else ""),
         "dnd": os.path.exists(dnd_f)}
tmp = state_f + ".tmp"
json.dump(state, open(tmp, "w"))
os.replace(tmp, state_f)
EOF
pkill -RTMIN+8 waybar 2>/dev/null || true
