#!/usr/bin/env bash
# yore-menu: wofi menu for the yore observer.
# Actions: status, log tail, open TUI, ask, toggle mic.

set -u
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

choice="$(printf '%s\n' "status" "recent events" "open log viewer" "ask yore" "mic toggle" | wofi --dmenu -p "yore")"

case "$choice" in
  status) foot -e bash -c "/home/yuv/bin/yore status; read -n1" ;;
  "recent events") foot -e bash -c "/home/yuv/bin/yore tail 30; read -n1" ;;
  "open log viewer") foot -e bash -c "cd $HOME/dev/yore/yore-log-tui && nix develop --command python main.py" ;;
  "ask yore")
    q="$(printf '' | wofi --dmenu -p 'ask yore')"
    [ -n "$q" ] && /home/yuv/bin/yore ask "$q" | /home/yuv/bin/say ;;
  "mic toggle") /home/yuv/bin/ai-mic toggle ;;
esac
