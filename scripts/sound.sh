#!/usr/bin/env bash
# sound: play one event from the interface sound pack.
#
#   sound <event>            play an event (workspace, open, close, notification,
#                            error, record_start, record_stop, lock, unlock, startup)
#   sound toggle             master switch: mute or unmute every event
#   sound toggle-event <ev>  enable or disable one event
#   sound preview            play every event in sequence (auditioning)
#   sound list               events and their state
#   sound status             master state
#
# State lives in $XDG_STATE_HOME/sound (default ~/.local/state/sound). Playing is
# fire-and-forget through pw-play, so it never blocks a keybind.

set -uo pipefail
export PATH="$HOME/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

DIR="${SOUND_DIR:-$HOME/.local/share/sounds/shell}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/sound"
MASTER="$STATE/muted"
VOLUME="${SOUND_VOLUME:-0.35}"

muted() { [ -e "$MASTER" ]; }
event_off() { [ -e "$STATE/off-$1" ]; }

case "${1:-}" in
  toggle)
    if muted; then
      rm -f "$MASTER"; echo "unmuted"
    else
      mkdir -p "$STATE"; touch "$MASTER"; echo "muted"
    fi
    ;;
  mute)
    mkdir -p "$STATE"; touch "$MASTER"; echo "muted"
    ;;
  unmute)
    rm -f "$MASTER"; echo "unmuted"
    ;;
  toggle-event)
    ev="${2:?usage: sound toggle-event <event>}"
    mkdir -p "$STATE"
    if event_off "$ev"; then rm -f "$STATE/off-$ev"; echo "$ev on"; else touch "$STATE/off-$ev"; echo "$ev off"; fi
    ;;
  status)
    if muted; then echo "muted"; else echo "unmuted"; fi
    ;;
  preview)
    for f in "$DIR"/*.wav; do
      ev="$(basename "$f" .wav)"
      printf '%s\n' "$ev"
      pw-play --volume="$VOLUME" "$f" >/dev/null 2>&1
      sleep 0.55
    done
    ;;
  list)
    for f in "$DIR"/*.wav; do
      ev="$(basename "$f" .wav)"
      if event_off "$ev"; then echo "$ev off"; else echo "$ev on"; fi
    done
    ;;
  "" | -h | --help)
    sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
    ;;
  *)
    ev="$1"
    [ -f "$DIR/$ev.wav" ] || exit 0
    muted && exit 0
    event_off "$ev" && exit 0
    pw-play --volume="$VOLUME" "$DIR/$ev.wav" >/dev/null 2>&1 &
    ;;
esac
