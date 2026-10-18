#!/usr/bin/env bash
# omni-status-preview: waybar JSON for custom/omni. Shows event count + latest summary.
set -u
python3 - <<'EOF'
import json, os
log = os.path.expanduser("~/.local/share/omni/events.jsonl")
try:
    lines = open(log).readlines()
    n = len(lines)
    last = json.loads(lines[-1]) if lines else {}
    summary = last.get("summary", "")[:30]
except (OSError, ValueError):
    n, summary = 0, "no events"
text = f"omni {n}" if n else "omni idle"
tip = f"{n} events logged\nlatest: {summary}\nleft: menu"
print(json.dumps({"text": text, "tooltip": tip, "class": "idle" if not n else ""}))
EOF
