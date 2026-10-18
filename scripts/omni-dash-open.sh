#!/usr/bin/env bash
# omni-dash-open: open the omni dashboard in the browser.
set -u
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"
URL="http://127.0.0.1:8899/"
if ! curl -sf -o /dev/null --max-time 2 "$URL"; then
  systemctl --user start omni-dash.service 2>/dev/null || /home/yuv/bin/omni-dash &
fi
brave-origin "$URL" 2>/dev/null || xdg-open "$URL" 2>/dev/null || echo "$URL"
