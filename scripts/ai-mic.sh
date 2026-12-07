#!/usr/bin/env bash
# ai-mic: host-side mic cum AI button. Toggle record -> whisper -> route by mode.
# Usage: ai-mic toggle | ai-mic mode <name> | ai-mic enable|disable <mode>
#        ai-mic always-on [on|off|toggle] | ai-mic kill | ai-mic status
set -u
CFG=$HOME/.config/ai-mic/modes.json
STATE=$HOME/.cache/ai-mic-state.json
WAV=$HOME/.cache/ai-mic.wav
RECPID_F=$HOME/.cache/ai-mic-rec.pid
MODEL=$HOME/.local/share/ai-mic/models/ggml-base.en.bin
LOG=$HOME/.local/share/yore/ai-mic.jsonl

init_state() {
  [ -f "$STATE" ] || echo '{"mode":"stt","recording":false,"always_on":false}' > "$STATE"
}
get() { python3 -c "import json;print(json.load(open('$STATE')).get('$1',''))"; }
set_state() {
  python3 - "$STATE" "$1" "$2" <<'EOF'
import json, sys
f, k, v = sys.argv[1], sys.argv[2], sys.argv[3]
s = json.load(open(f))
s[k] = json.loads(v)
json.dump(s, open(f + ".tmp", "w"))
import os; os.replace(f + ".tmp", f)
EOF
  pkill -RTMIN+9 waybar 2>/dev/null || true
}
mode_enabled() { python3 -c "import json;print(json.load(open('$CFG')).get('$1',{}).get('enabled',False))"; }
log_event() { mkdir -p "$(dirname "$LOG")"; echo "{\"ts\":\"$(date -u +%FT%TZ)\",\"event\":\"$1\",\"mode\":\"$(get mode)\",\"text\":\"$2\"}" >> "$LOG"; }

stop_rec() {
  if [ -f "$RECPID_F" ]; then
    kill -INT "$(cat "$RECPID_F")" 2>/dev/null || true
    rm -f "$RECPID_F"
  fi
  pkill -INT -f "pw-record.*ai-mic.wav" 2>/dev/null || true
}

start_rec() {
  stop_rec
  check_mic
  rm -f "$WAV"
  pw-record --rate 16000 --channels 1 "$WAV" & echo $! > "$RECPID_F"
  set_state recording true
}

check_mic() {
  if wpctl get-volume @DEFAULT_SOURCE@ 2>/dev/null | grep -qi muted; then
    echo "ai-mic: mic is MUTED — unmuting" >&2
    wpctl set-mute @DEFAULT_SOURCE@ 0
  fi
}

has_audio() {
  [ -f "$WAV" ] || return 1
  python3 - "$WAV" <<'EOF'
import struct, sys, wave
try:
    w = wave.open(sys.argv[1])
    n, samp = w.getnframes(), w.getsampwidth()
    raw = w.readframes(min(n, 16000 * 5))
    w.close()
    fmt = {1: "b", 2: "h", 4: "i"}.get(samp)
    vals = struct.unpack("<" + fmt * (len(raw) // samp), raw) if fmt else (0,)
    peak = max(abs(v) for v in vals) if vals else 0
    full = float(2 ** (samp * 8 - 1))
    sys.exit(0 if peak / full > 0.005 else 1)
except Exception:
    sys.exit(1)
EOF
}

transcribe() {
  sleep 0.4
  local txt=""
  if [ -f "$WAV" ]; then
    if ! has_audio; then
      echo "ai-mic: silence captured (mic muted or no input) — skipping" >&2
      return 0
    fi
    txt=$(whisper-cli -m $MODEL -f $WAV -nt 2>/dev/null | tr -s '[:space:]' ' ' | sed 's/^ *//;s/ *$//')
  fi
  if [[ "$txt" =~ ^\[[A-Z_\ ]+\]$ ]] || [ -z "$txt" ]; then
    echo "ai-mic: empty/artifact transcript" >&2
    txt=""
  fi
  printf '%s' "$txt"
}

route() {
  local txt="$1" mode="$2"
  [ -z "$txt" ] && return 0
  log_event transcript "$txt"
  case "$mode" in
    stt) printf '%s' "$txt" | /home/yuv/.nix-profile/bin/wtype - ;;
    agent)
      if [ "$(/home/yuv/bin/overseer pending-count 2>/dev/null || echo 0)" -gt 0 ]; then
        echo "ai-mic [herald]: $txt" >&2
        /home/yuv/bin/overseer voice "$txt"
      else
        ans="$(/home/yuv/bin/yore ask "$txt")"
        echo "ai-mic [agent]: $txt -> $ans" >&2
        printf '%s' "$ans" | /home/yuv/bin/yore-say
      fi ;;
    computer-use) echo "ai-mic [computer-use stub]: $txt" >&2 ;;
  esac
}

do_toggle() {
  init_state
  if [ "$(get recording)" = "True" ]; then
    stop_rec
    set_state recording false
    local txt; txt=$(transcribe)
    route "$txt" "$(get mode)"
    if [ "$(get always_on)" = "True" ]; then
      start_rec
    fi
  else
    local mode; mode=$(get mode)
    if [ "$(mode_enabled "$mode")" != "True" ]; then
      echo "ai-mic: mode '$mode' is disabled" >&2; return 1
    fi
    start_rec
  fi
}

case "${1:-toggle}" in
  toggle) do_toggle ;;
  mode)
    init_state; mode="${2:?usage: ai-mic mode <stt|agent|computer-use>}"
    python3 -c "import json;assert '$mode' in json.load(open('$CFG')),'unknown mode'"
    set_state mode "\"$mode\""; echo "ai-mic mode: $mode" ;;
  enable|disable)
    what="$1"; mode="${2:?usage: ai-mic $what <mode>}"
    python3 - "$CFG" "$mode" "$([ "$what" = enable ] && echo true || echo false)" <<'EOF'
import json, sys, os
f, m, v = sys.argv[1], sys.argv[2], sys.argv[3] == "true"
c = json.load(open(f)); c[m]["enabled"] = v
json.dump(c, open(f + ".tmp", "w")); os.replace(f + ".tmp", f)
EOF
    echo "ai-mic: $mode $what$( [ "$what" = enable ] && echo d || true)" ;;
  always-on)
    init_state; arg="${2:-toggle}"
    cur=$(get always_on); new=false
    case "$arg" in on) new=true;; off) new=false;;
      *) [ "$cur" = "True" ] && new=false || new=true;; esac
    set_state always_on "$([ "$new" = true ] && echo true || echo false)"
    if [ "$new" = true ]; then
      [ "$(get recording)" = "True" ] || start_rec
      echo "ai-mic: always-on ENABLED (mic live)"
    else
      [ "$(get recording)" = "True" ] && { stop_rec; set_state recording false; }
      echo "ai-mic: always-on disabled"
    fi ;;
  kill)
    stop_rec
    init_state; set_state recording false; set_state always_on false
    rm -f "$RECPID_F"
    echo "ai-mic: killed (recording stopped, always-on off)" ;;
  status) init_state; cat "$STATE" ;;
  *) echo "usage: ai-mic toggle|mode|enable|disable|always-on|kill|status" >&2; exit 1 ;;
esac
