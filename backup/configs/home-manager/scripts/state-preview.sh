#!/usr/bin/env bash
# state-preview: waybar JSON for custom/idle and custom/nightlight.
# Plain text indicators, no icons. JSON built with python so
# newlines/quotes are escaped correctly (hand-rolled printf broke waybar).
# Usage: state-preview idle | state-preview nightlight

set -u
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

case "${1:-}" in
idle)
  if [[ -f $HOME/.local/state/hypr/indicators/stay-awake ]]; then
    python3 -c 'import json; print(json.dumps({"text":"awake on","tooltip":"Idle disabled (stay awake)\nleft: allow idle","class":"on"}))'
  else
    python3 -c 'import json; print(json.dumps({"text":"awake off","tooltip":"Idle enabled (locks in 5 min)\nleft: stay awake","class":"off"}))'
  fi
  ;;
nightlight)
  if ! pgrep -x hyprsunset >/dev/null 2>&1; then
    python3 -c 'import json; print(json.dumps({"text":"night off","tooltip":"Nightlight off (hyprsunset not running)\nleft: toggle","class":"off"}))'
  else
    temp="$(hyprctl hyprsunset temperature 2>/dev/null | grep -oE '[0-9]+' | head -1)"
    if [[ -n $temp ]] && ((temp < 6000)); then
      python3 -c 'import json,sys; print(json.dumps({"text":"night on","tooltip":"Nightlight " + sys.argv[1] + "K\nleft: toggle","class":"on"}))' "$temp"
    else
      python3 -c 'import json; print(json.dumps({"text":"night off","tooltip":"Nightlight off\nleft: toggle","class":"off"}))'
    fi
  fi
  ;;
esac
