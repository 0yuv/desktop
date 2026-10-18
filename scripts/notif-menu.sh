#!/usr/bin/env bash
# notif-menu: wofi popup listing all notifications with view/dismiss/clear/DND.
# Clear/dismiss go through DBus CloseNotification so the listener's in-memory
# queue is emptied too (file-only edits get resurrected on the next notify).
set -u
ACTIVE=$HOME/.cache/notifs.json
DND=$HOME/.cache/notif-dnd

close_id() {
    busctl --user call org.freedesktop.Notifications /org/freedesktop/Notifications \
        org.freedesktop.Notifications CloseNotification u "$1" >/dev/null 2>&1
}

menu() {
    local items=("$@")
    printf '%s\n' "${items[@]}" | wofi --show dmenu --prompt "Notifications:"
}

count=$(python3 -c "import json;print(len(json.load(open('$ACTIVE'))))" 2>/dev/null || echo 0)
[ "$count" = "0" ] && count=0

entries=()
if [ "$count" -gt 0 ]; then
    while IFS=$'\t' read -r id app summary; do
        entries+=("[$id] ${app:+$app: }$summary")
    done < <(python3 -c "
import json
for n in json.load(open('$ACTIVE')):
    print(f\"{n['id']}\t{n['app']}\t{n['summary']}\")")
fi
if [ -f "$DND" ]; then entries+=("DND: on (click to disable)"); else entries+=("DND: off (click to enable)"); fi
entries+=("clear all")

[ "${#entries[@]}" -eq 0 ] && exit 0
pick=$(menu "${entries[@]}") || exit 0

case "$pick" in
    "DND: off"*)
        touch "$DND"; ~/bin/notif-refresh-state; exit 0 ;;
    "DND: on"*)
        rm -f "$DND"; ~/bin/notif-refresh-state; exit 0 ;;
    "clear all")
        ids=$(python3 -c "import json; print(' '.join(str(n['id']) for n in json.load(open('$ACTIVE'))))" 2>/dev/null)
        for nid in $ids; do close_id "$nid"; done
        sleep 0.3
        python3 -c "open('$ACTIVE','w').write('[]')"
        ~/bin/notif-refresh-state
        hyprctl dismissnotify >/dev/null 2>&1 || true
        exit 0 ;;
esac

nid=$(echo "$pick" | sed 's/^\[\([0-9]*\)\].*/\1/')
body=$(python3 -c "
import json
for n in json.load(open('$ACTIVE')):
    if n['id']==$nid:
        print(n['app']+': '+n['summary']+('\n'+n['body'] if n['body'] else ''))")
action=$(printf 'dismiss\nback' | wofi --show dmenu --prompt "$body") || exit 0
if [ "$action" = "dismiss" ]; then
    close_id "$nid"
    sleep 0.2
    python3 -c "
import json
ns=[n for n in json.load(open('$ACTIVE')) if n['id']!=$nid]
json.dump(ns, open('$ACTIVE','w'))"
    ~/bin/notif-refresh-state
fi
