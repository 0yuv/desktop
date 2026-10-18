#!/usr/bin/env bash
# bb-bridge: bottom-bar <-> host conduit
#  type.txt   -> typed AT CURSOR via wtype (STT output)
#  launch.txt -> each line is an app key; spawns the mapped command detached
set -u
DIR=/run/user/1000/bb
TYPE_F=$DIR/type.txt
LAUNCH_F=$DIR/launch.txt
CMD_F=$DIR/cmd.txt
mkdir -p "$DIR"
touch "$TYPE_F" "$LAUNCH_F" "$CMD_F"

declare -A APPS=(
  [brave-origin]="$HOME/bin/brave-origin"
  [obsidian]="obsidian"
  [syncthing]="syncthing"
  [foot]="foot"
)

while true; do
  sleep 0.2

  # --- STT text injection at cursor ---
  if [ -s "$TYPE_F" ]; then
    TXT=$(cat "$TYPE_F")
    : > "$TYPE_F"
    if [ -n "$TXT" ]; then
      printf '%s' "$TXT" | /home/yuv/.nix-profile/bin/wtype -
    fi
  fi

  # --- pinned app launching ---
  if [ -s "$LAUNCH_F" ]; then
    while IFS= read -r key; do
      key=$(echo "$key" | tr -d '[:space:]')
      [ -z "$key" ] && continue
      cmd=${APPS[$key]:-}
      if [ -n "$cmd" ]; then
        setsid nohup $cmd >/dev/null 2>&1 &
      fi
    done < "$LAUNCH_F"
    : > "$LAUNCH_F"
  fi
done
