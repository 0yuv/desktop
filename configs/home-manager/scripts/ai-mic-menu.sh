#!/usr/bin/env bash
# ai-mic-menu: wofi popup to switch mode / enable-disable per mode / always-on / kill.
set -u
CFG=$HOME/.config/ai-mic/modes.json
pick=$(printf 'switch mode\ntoggle always-on\nkill mic\n%s' "$(python3 -c "
import json
c = json.load(open('$CFG'))
for m, v in c.items():
    print(('disable ' if v['enabled'] else 'enable ') + m + ' (' + v['label'] + ')')")" | wofi --show dmenu --prompt "ai-mic:") || exit 0
case "$pick" in
  "switch mode")
    m=$(python3 -c "import json;print('\n'.join(json.load(open('$CFG')).keys()))" | wofi --show dmenu --prompt "mode:") || exit 0
    ~/bin/ai-mic mode "$m" ;;
  "toggle always-on") ~/bin/ai-mic always-on toggle ;;
  "kill mic") ~/bin/ai-mic kill ;;
  enable\ *) ~/bin/ai-mic enable "$(echo "$pick" | awk '{print $2}')" ;;
  disable\ *) ~/bin/ai-mic disable "$(echo "$pick" | awk '{print $2}')" ;;
esac
