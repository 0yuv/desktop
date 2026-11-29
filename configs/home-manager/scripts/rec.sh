#!/usr/bin/env bash
# Lightweight Wayland screen recorder on wf-recorder (no daemon, no GUI).
# Uses the compositor's own screencopy path with VAAPI H.264 encode and
# optional PipeWire audio, instead of a heavyweight OBS-style stack.
# Usage: rec [toggle|start|stop|status|preview|menu] [fullscreen|smart|region|windows] [none|mic|system]
#
#   rec                          toggle: start fullscreen / stop
#   rec start                    fullscreen, no audio
#   rec start smart              pick a region with the frozen-frame picker
#   rec start fullscreen mic     include the default microphone
#   rec start fullscreen system  include desktop audio (sink monitor)
#   rec stop                     stop and finalize the file
#   rec status                   "idle" or "recording MM:SS <file>"
#   rec preview                  Waybar JSON for the bottom-bar button
#   rec menu                     wofi menu of recording actions
#
# Output: /home/yuv/temp/recording_<timestamp>.mp4
# Feedback: hyprctl notify, so routine capture stays out of notification history.

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

SAVE_DIR="/home/yuv/temp"
RUNTIME="${XDG_RUNTIME_DIR:-/tmp}"
PID_FILE="$RUNTIME/yuv-rec.pid"
STATE_FILE="$RUNTIME/yuv-rec.json"

QP=26

USAGE='Usage: rec [toggle|start|stop|status|preview|menu] [fullscreen|smart|region|windows] [none|mic|system]'

notify() {
  hyprctl notify -1 3000 "rgb(eeeeee)" "$1" >/dev/null 2>&1 || true
}

focused_monitor() {
  hyprctl monitors -j | jq -r '.[] | select(.focused) | .name'
}

node_name() {
  wpctl inspect "$1" 2>/dev/null | grep -m1 'node.name' | cut -d'"' -f2
}

is_recording() {
  [[ -f $PID_FILE ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null
}

elapsed() {
  local start
  start="$(jq -r '.start // 0' "$STATE_FILE" 2>/dev/null || echo 0)"
  [[ $start == 0 ]] && {
    echo 0
    return
  }
  echo $(($(date +%s) - start))
}

cleanup_state() {
  rm -f "$PID_FILE" "$STATE_FILE"
}

start() {
  local mode="${1:-fullscreen}"
  local audio="${2:-none}"

  if is_recording; then
    notify "Already recording — press again to stop"
    exit 0
  fi
  cleanup_state

  mkdir -p "$SAVE_DIR"

  local file geo=()
  file="$SAVE_DIR/recording_$(date +%Y%m%d_%H%M%S).mp4"

  case "$mode" in
  fullscreen)
    geo=(-o "$(focused_monitor)")
    ;;
  smart | region | windows)
    local picked
    picked="$(/home/yuv/bin/shot-region "$mode")" || exit 0
    [[ -z $picked ]] && exit 0
    geo=(-g "$picked")
    ;;
  *)
    echo "Usage: rec start [fullscreen|smart|region|windows] [mic|system|none]" >&2
    exit 1
    ;;
  esac

  local audio_args=()
  case "$audio" in
  mic)
    local dev
    dev="$(node_name @DEFAULT_SOURCE@)"
    [[ -z $dev ]] && {
      notify "No microphone found"
      exit 1
    }
    audio_args=(-a "$dev" --audio-backend=pipewire)
    ;;
  system)
    local sink
    sink="$(node_name @DEFAULT_SINK@)"
    [[ -z $sink ]] && {
      notify "No audio output found"
      exit 1
    }
    audio_args=(-a "$sink.monitor" --audio-backend=pipewire)
    ;;
  none) ;;
  *)
    echo "$USAGE" >&2
    exit 1
    ;;
  esac

  local codec_args=(-c h264_vaapi -p qp="$QP")
  # VAAPI offloads a full-monitor capture to the Radeon 610M, but on this
  # driver a geometry-limited (region) VAAPI capture can wedge wf-recorder
  # without finalizing the file, so regions use fast software x264 instead.
  # Missing render node also falls back to software.
  if [[ $mode != fullscreen || ! -e /dev/dri/renderD128 ]]; then
    codec_args=(-c libx264 -p preset=ultrafast -p crf=28)
  fi

  notify "Recording started${audio:+, $audio}"

  # Background the capture and disown it so the keybind returns at once and
  # the recorder outlives this script. $! is the wf-recorder PID itself
  # (setsid would fork and hand back the wrong one).
  wf-recorder "${geo[@]}" "${codec_args[@]}" "${audio_args[@]}" \
    -f "$file" >/dev/null 2>&1 &
  local pid=$!
  disown "$pid" 2>/dev/null || true

  echo "$pid" >"$PID_FILE"
  jq -n --arg file "$file" --argjson start "$(date +%s)" \
    --arg mode "$mode" --arg audio "$audio" \
    '{file:$file, start:$start, mode:$mode, audio:$audio}' >"$STATE_FILE"

  sleep 0.5
  if ! kill -0 "$pid" 2>/dev/null; then
    cleanup_state
    notify "Recording failed to start"
    poke_bar
    exit 1
  fi
  poke_bar
}

stop() {
  if ! is_recording; then
    cleanup_state
    poke_bar
    notify "Not recording"
    exit 0
  fi

  local pid file
  pid="$(cat "$PID_FILE")"
  file="$(jq -r '.file // empty' "$STATE_FILE" 2>/dev/null || true)"

  # SIGINT lets wf-recorder flush the moov atom so the MP4 is playable.
  kill -INT "$pid" 2>/dev/null || true
  local waited=0
  while kill -0 "$pid" 2>/dev/null && ((waited < 50)); do
    sleep 0.1
    ((waited++))
  done
  if kill -0 "$pid" 2>/dev/null; then
    kill -TERM "$pid" 2>/dev/null || true
    sleep 0.3
    kill -KILL "$pid" 2>/dev/null || true
  fi

  cleanup_state
  poke_bar

  if [[ -n $file && -s $file ]]; then
    notify "Saved $(basename "$file")"
  else
    notify "Recording stopped (nothing written)"
  fi
}

status() {
  if ! is_recording; then
    echo "idle"
    return
  fi
  local file secs
  file="$(jq -r '.file // empty' "$STATE_FILE" 2>/dev/null || true)"
  secs="$(elapsed)"
  printf 'recording %02d:%02d %s\n' $((secs / 60)) $((secs % 60)) "$file"
}

# Poke the bottom Waybar so the recording indicator updates immediately.
poke_bar() {
  pkill -RTMIN+11 waybar 2>/dev/null || true
}

preview() {
  if ! is_recording; then
    printf '%s\n' '{"text":"rec off","tooltip":"Not recording\nleft: start/stop\nright: menu","class":"off"}'
    return
  fi

  local secs file audio clock name tip
  secs="$(elapsed)"
  file="$(jq -r '.file // empty' "$STATE_FILE" 2>/dev/null || true)"
  audio="$(jq -r '.audio // "none"' "$STATE_FILE" 2>/dev/null || echo none)"
  clock="$(printf '%02d:%02d' $((secs / 60)) $((secs % 60)))"
  name="${file##*/}"
  tip="$(printf 'Recording %s\n%s\naudio: %s\nleft: stop\nright: menu' \
    "$clock" "${name:-unknown}" "$audio")"
  jq -cn --arg text "rec $clock" --arg tooltip "$tip" \
    '{text:$text, tooltip:$tooltip, class:"on"}'
}

menu() {
  local choice
  choice="$(printf 'start fullscreen\nstart fullscreen + mic\nstart fullscreen + system audio\nstart region\nstart region + mic\nstop\nopen recordings folder' |
    wofi --dmenu --prompt 'rec:' --lines 7)" || exit 0

  case "$choice" in
  "start fullscreen") start fullscreen none ;;
  "start fullscreen + mic") start fullscreen mic ;;
  "start fullscreen + system audio") start fullscreen system ;;
  "start region") start region none ;;
  "start region + mic") start region mic ;;
  "stop") stop ;;
  "open recordings folder") xdg-open "$SAVE_DIR" >/dev/null 2>&1 & ;;
  esac
}

case "${1:-toggle}" in
toggle)
  if is_recording; then stop; else start fullscreen none; fi
  ;;
start) start "${2:-fullscreen}" "${3:-none}" ;;
stop) stop ;;
status) status ;;
preview) preview ;;
menu) menu ;;
*)
  echo "$USAGE" >&2
  exit 1
  ;;
esac
