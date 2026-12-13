#!/usr/bin/env bash
# ai-mic: host-side mic cum AI button. Toggle record -> whisper -> route by mode.
# Usage: ai-mic toggle | ai-mic mode <name> | ai-mic enable|disable <mode>
#        ai-mic always-on [on|off|toggle] | ai-mic kill | ai-mic status
#        ai-mic test-live <wav>   (replay a wav through the live pipeline)
#
# STT models live in ~/.local/share/ai-mic/models. Two are used:
#   final: accurate pass over the whole recording, published to the mode route
#   live:  fast pass over 2.5 s chunks while recording, published to $LIVE
# Defaults are measured on this host (Ryzen 3 7320U, 4 physical cores, CPU only):
# small.en final RTF 0.29-0.33 at 4 threads; base.en live chunk ~1.6 s per 2.5 s.
# Override with env vars or ~/.config/ai-mic/stt.env (KEY=VALUE, sourced):
#   AI_MIC_MODEL        final model file  (default ggml-small.en.bin)
#   AI_MIC_LIVE_MODEL   live model file   (default ggml-base.en.bin)
#   AI_MIC_THREADS      whisper threads   (default 4; 8 is slower on SMT)
#   AI_MIC_LIVE         on|off            (default on)
#   AI_MIC_LIVE_CHUNK   seconds per live chunk (default 2.5)
#   AI_MIC_LIVE_FILE    live text path    (default ~/.cache/ai-mic-live.txt)
#   AI_MIC_MIN_MEM_MB   fall back to base.en below this much free RAM (default 900)
# Every whisper call is bounded by a timeout; nothing here waits on the recorder.
set -u
CFG=$HOME/.config/ai-mic/modes.json
STATE=$HOME/.cache/ai-mic-state.json
WAV=$HOME/.cache/ai-mic.wav
RECPID_F=$HOME/.cache/ai-mic-rec.pid
MODEL_DIR=$HOME/.local/share/ai-mic/models
LOG=$HOME/.local/share/yore/ai-mic.jsonl
SELF_DIR=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)

# Optional knob file; env vars win over it.
STT_ENV=${AI_MIC_ENV:-$HOME/.config/ai-mic/stt.env}
[ -r "$STT_ENV" ] && . "$STT_ENV"
AI_MIC_MODEL=${AI_MIC_MODEL:-ggml-small.en.bin}
AI_MIC_LIVE_MODEL=${AI_MIC_LIVE_MODEL:-ggml-base.en.bin}
THREADS=${AI_MIC_THREADS:-4}
LIVE_CHUNK=${AI_MIC_LIVE_CHUNK:-2.5}
LIVE=${AI_MIC_LIVE_FILE:-$HOME/.cache/ai-mic-live.txt}
LIVE_PID_F=$HOME/.cache/ai-mic-live.pid
LIVE_ON=${AI_MIC_LIVE:-on}
MIN_MEM_MB=${AI_MIC_MIN_MEM_MB:-900}
DECODE_TIMEOUT=${AI_MIC_DECODE_TIMEOUT:-180}
MODEL=""
LIVE_MODEL=""

model_path() { [ -f "$MODEL_DIR/$1" ] && printf '%s' "$MODEL_DIR/$1"; }

avail_mem_mb() {
  awk '/^MemAvailable:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null || echo 0
}

# Final model: requested, then base.en, then any model present. A model over
# 300 MB is skipped for this call when free RAM is under the floor, so a press
# never thrashes the box; base.en covers the transcript instead.
pick_model() {
  local p
  p=$(model_path "$AI_MIC_MODEL")
  if [ -n "$p" ] && [ "$(stat -c %s "$p" 2>/dev/null || echo 0)" -gt 300000000 ] &&
     [ "$(avail_mem_mb)" -lt "$MIN_MEM_MB" ]; then
    echo "ai-mic: $(basename "$p") wants ~770MB, only $(avail_mem_mb)MB free — base.en this time" >&2
    p=$(model_path ggml-base.en.bin)
  fi
  [ -z "$p" ] && p=$(model_path ggml-base.en.bin)
  [ -z "$p" ] && p=$(ls "$MODEL_DIR"/ggml-*.bin 2>/dev/null | head -1)
  MODEL=$p
  if [ -n "$p" ] && [ ! -f "$MODEL_DIR/$AI_MIC_MODEL" ] &&
     [ "$AI_MIC_MODEL" != "ggml-base.en.bin" ]; then
    echo "ai-mic: $AI_MIC_MODEL not found — using $(basename "$p")" >&2
  fi
}

# Live model: requested, then base.en, then whatever the final pass uses.
pick_live_model() {
  local p
  p=$(model_path "$AI_MIC_LIVE_MODEL")
  [ -z "$p" ] && p=$(model_path ggml-base.en.bin)
  [ -z "$p" ] && p=$MODEL
  LIVE_MODEL=$p
}

live_helper() {
  local c
  for c in "$SELF_DIR/ai-mic-live.sh" "$HOME/.config/home-manager/scripts/ai-mic-live.sh" \
           "$HOME/bin/ai-mic-live" "$HOME/bin/ai-mic-live.sh"; do
    [ -x "$c" ] && { printf '%s' "$c"; return 0; }
  done
  return 1
}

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

stop_live() {
  if [ -f "$LIVE_PID_F" ]; then
    local pid i
    pid=$(cat "$LIVE_PID_F" 2>/dev/null)
    [ -n "$pid" ] && kill -TERM "$pid" 2>/dev/null
    i=0
    while [ $i -lt 10 ] && [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; do
      sleep 0.2; i=$((i + 1))
    done
    [ -n "$pid" ] && kill -KILL "$pid" 2>/dev/null
    rm -f "$LIVE_PID_F"
  fi
  : > "$LIVE" 2>/dev/null || true
}

start_live() {
  case "$LIVE_ON" in off|0|false|no) return 0 ;; esac
  local helper m
  helper=$(live_helper) || { echo "ai-mic: ai-mic-live helper not found — live partials off" >&2; return 0; }
  pick_live_model
  m=$LIVE_MODEL
  [ -n "$m" ] || return 0
  ( "$helper" "$WAV" "$LIVE" "$m" "$THREADS" "$LIVE_CHUNK" "$RECPID_F" \
      >/dev/null 2>&1 & echo $! > "$LIVE_PID_F" )
}

stop_rec() {
  stop_live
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
  : > "$LIVE" 2>/dev/null || true
  pw-record --rate 16000 --channels 1 "$WAV" & echo $! > "$RECPID_F"
  set_state recording true
  start_live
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
  pick_model
  if [ -f "$WAV" ]; then
    if ! has_audio; then
      echo "ai-mic: silence captured (mic muted or no input) — skipping" >&2
      return 0
    fi
    if [ -z "$MODEL" ]; then
      echo "ai-mic: no whisper model in $MODEL_DIR — cannot transcribe" >&2
      return 0
    fi
    txt=$(timeout "$DECODE_TIMEOUT" whisper-cli -m "$MODEL" -f "$WAV" -nt -t "$THREADS" 2>/dev/null \
          | tr -s '[:space:]' ' ' | sed 's/^ *//;s/ *$//')
  fi
  # whisper marks non-speech as [BRACKETS] or (parentheses); on quiet input that
  # is all it returns. Drop those instead of typing/logging them.
  case "$txt" in
    ""|"["*"]"|"("*")")
      echo "ai-mic: empty/artifact transcript" >&2
      txt="" ;;
  esac
  printf '%s' "$txt"
}

route() {
  local txt="$1" mode="$2"
  [ -z "$txt" ] && return 0
  log_event transcript "$txt"
  case "$mode" in
    stt) printf '%s' "$txt" | $HOME/.nix-profile/bin/wtype - ;;
    agent)
      if [ "$($HOME/bin/yore-voice pending-count 2>/dev/null || echo 0)" -gt 0 ]; then
        echo "ai-mic [voice]: $txt" >&2
        $HOME/bin/yore-voice voice "$txt"
      else
        ans="$($HOME/bin/yore ask "$txt")"
        echo "ai-mic [agent]: $txt -> $ans" >&2
        printf '%s' "$ans" | $HOME/bin/yore-say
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

# Replay a WAV through the live pipeline the way a recording arrives: a feeder
# grows ~/.cache/ai-mic.wav in real time (like pw-record), the live helper reads
# chunks while it grows, then the final pass runs on the whole file. Prints the
# live file as it changes, then the final transcript; never routes.
do_test_live() {
  local src="${1:?usage: ai-mic test-live <wav>}"
  [ -f "$src" ] || { echo "ai-mic: no such file: $src" >&2; return 1; }
  init_state
  stop_rec
  rm -f "$WAV"
  : > "$LIVE"
  python3 - "$src" "$WAV" <<'EOF' >/dev/null 2>&1 &
import struct, sys, time, wave
src, dst = sys.argv[1], sys.argv[2]
w = wave.open(src)
rate, ch, samp = w.getframerate(), w.getnchannels(), w.getsampwidth()
block = ch * samp
hdr = (b"RIFF" + struct.pack("<I", 8) + b"WAVEfmt " +
       struct.pack("<IHHIIHH", 16, 1, ch, rate, rate * block, block, samp * 8) +
       b"data" + struct.pack("<I", 0))
f = open(dst, "wb")
f.write(hdr)
f.flush()
step = int(rate * 0.25) * block      # 0.25 s per write, paced at real time
n = 0
while True:
    frames = w.readframes(step // block)
    if not frames:
        break
    f.write(frames)
    f.flush()
    n += len(frames)
    time.sleep(0.25)
w.close()
f.seek(4); f.write(struct.pack("<I", 36 + n))
f.seek(40); f.write(struct.pack("<I", n))
f.close()
EOF
  local feeder=$!
  echo "$feeder" > "$RECPID_F"
  set_state recording true
  start_live
  echo "ai-mic test-live: $src -> $WAV (feeder pid $feeder)"
  local last="" cur
  while kill -0 "$feeder" 2>/dev/null; do
    cur=$(cat "$LIVE" 2>/dev/null)
    if [ -n "$cur" ] && [ "$cur" != "$last" ]; then
      printf '[%s %6sB] %s\n' "$(date +%T)" "$(wc -c < "$LIVE")" "$cur"
      last=$cur
    fi
    sleep 2.5
  done
  wait "$feeder" 2>/dev/null
  stop_rec
  set_state recording false
  local txt; txt=$(transcribe)
  echo "FINAL: $txt"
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
  test-live) do_test_live "${2:-}" ;;
  status) init_state; cat "$STATE" ;;
  *) echo "usage: ai-mic toggle|mode|enable|disable|always-on|kill|test-live|status" >&2; exit 1 ;;
esac
