#!/usr/bin/env bash
# music-preview: waybar JSON for custom/music. Plain artist - title text.
# Click toggles play/pause, scroll changes track.

set -u
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

python3 - <<'EOF'
import html
import json, subprocess

def run(*args):
    try:
        out = subprocess.run(args, capture_output=True, text=True, timeout=2)
        return out.stdout.strip() if out.returncode == 0 else ""
    except Exception:
        return ""

players = run("playerctl", "-l")
if not players:
    print(json.dumps({"text": "no music", "tooltip": "No players found", "class": "empty"}))
    raise SystemExit

status = run("playerctl", "status") or "Stopped"
raw_meta = run("playerctl", "metadata", "--format", "{{artist}} - {{title}}") or run(
    "playerctl", "metadata", "--format", "{{title}}") or "unknown"
player = players.splitlines()[0] if players else ""

meta = html.escape(raw_meta[:30], quote=False)
text = meta
if status == "Playing":
    cls = "playing"
elif status == "Paused":
    cls = "paused"
    text = "paused " + text
else:
    cls = "stopped"

print(json.dumps({
    "text": text,
    "tooltip": f"{player}: {html.escape(raw_meta, quote=False)}\nleft: play/pause  scroll: next/prev",
    "class": cls,
}))
EOF
