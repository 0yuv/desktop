#!/usr/bin/env bash
# ai-mic-live: bounded live partials for ai-mic, one process per recording.
#
# Reads the WAV that pw-record is still writing (its data chunk is valid audio
# before the header is finalised), decodes it in fixed chunks with a small/fast
# model, and rewrites the live text file after each chunk. The final, full-file
# transcription with the accurate model stays in ai-mic.sh; nothing here routes
# or logs.
#
# Usage: ai-mic-live.sh <wav> <live-out> <model> <threads> <chunk-secs> <rec-pid-file>
#
# Bounds: one decode at a time, each capped by `timeout`, window capped at
# AI_MIC_LIVE_WINDOW seconds, exits when the recorder pid disappears.
set -u
WAV=${1:?wav}
OUT=${2:?live out}
MODEL=${3:?model}
THREADS=${4:-4}
CHUNK=${5:-2.5}
RECPID_F=${6:?rec pid file}
WINDOW=${AI_MIC_LIVE_WINDOW:-12}
DECODE_TIMEOUT=${AI_MIC_LIVE_TIMEOUT:-8}
PEAK_MIN=${AI_MIC_LIVE_PEAK:-0.005}   # fraction of full scale; below = silence
TEXT_CAP=${AI_MIC_LIVE_CAP:-800}      # characters kept in the live line
WORK=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/ai-mic-live.XXXXXX") || exit 0
# Sweep temp dirs left behind by a previous session that was SIGKILLed (6h guard).
find "${XDG_RUNTIME_DIR:-/tmp}" -maxdepth 1 -name 'ai-mic-live.*' -mmin +360 \
  -exec rm -rf {} + 2>/dev/null
DECPID=""
SLEEPPID=""
COMMIT=0
TEXT=""
LAST=""

cleanup() {
  [ -n "$DECPID" ] && kill -TERM "$DECPID" 2>/dev/null
  [ -n "$SLEEPPID" ] && kill -TERM "$SLEEPPID" 2>/dev/null
  rm -rf "$WORK"
  exit 0
}
trap cleanup TERM INT HUP

# Pull one chunk out of the growing WAV: prints "<total> <chunk-start> <dur> <peak> <ok>",
# where ok=1 when the chunk is long enough and loud enough to decode. Writes the
# chunk as a self-contained WAV for whisper-cli. `total` is the new commit point:
# every tick decodes only audio that has not been decoded yet.
read_chunk() {
  python3 - "$WAV" "$COMMIT" "$WORK/chunk.wav" "$WINDOW" "$PEAK_MIN" <<'PY'
import struct, sys

path, commit, out = sys.argv[1], int(sys.argv[2]), sys.argv[3]
window, peak_min = float(sys.argv[4]), float(sys.argv[5])
empty = "0 0 0 0 0"
try:
    data = open(path, "rb").read()
except OSError:
    print(empty); sys.exit(0)

# Walk RIFF chunks. pw-record writes fmt + data up front with a zero data size
# and patches the sizes on close, so the PCM body is readable mid-recording.
i, rate, ch, bits, off = 12, 0, 1, 0, None
while i + 8 <= len(data):
    cid, size = data[i:i + 4], struct.unpack("<I", data[i + 4:i + 8])[0]
    if cid == b"fmt " and i + 24 <= len(data):
        _, ch, rate, _, _, bits = struct.unpack("<HHIIHH", data[i + 8:i + 24])
    elif cid == b"data":
        off = i + 8
        break
    if size > len(data):
        break
    i += 8 + size + (size & 1)
samp = bits // 8
if off is None or not rate or samp not in (1, 2, 4):
    print(empty); sys.exit(0)

pcm = data[off:]
total = len(pcm)
if total < commit:            # file restarted: start over
    commit = 0
block = samp * ch
maxb = int(window * rate) * block
start = commit
if total - start > maxb:      # too far behind: slide window, drop stale audio
    start = total - maxb
    start -= start % block
dur = (total - start) / float(rate * ch * samp)
chunk = pcm[start:]
if not chunk:
    print(f"{total} {start} 0 0 0"); sys.exit(0)

fmt = {1: "b", 2: "h", 4: "i"}[samp]
try:
    vals = struct.unpack("<" + fmt * (len(chunk) // samp), chunk)
    peak = max(abs(v) for v in vals) / float(2 ** (samp * 8 - 1))
except (struct.error, ValueError):
    peak = 0.0

ok = 1 if (dur >= 0.5 and peak >= peak_min) else 0
hdr = (b"RIFF" + struct.pack("<I", 36 + len(chunk)) + b"WAVEfmt " +
       struct.pack("<IHHIIHH", 16, 1, ch, rate, rate * ch * samp, block, samp * 8) +
       b"data" + struct.pack("<I", len(chunk)))
with open(out, "wb") as f:
    f.write(hdr)
    f.write(chunk)
print(f"{total} {start} {dur:.2f} {peak:.4f} {ok}")
PY
}

# Keep the tail of the live line, on a word boundary, so the file stays small.
append_text() {
  local add="$1"
  TEXT="${TEXT:+$TEXT }$add"
  if [ "${#TEXT}" -gt "$TEXT_CAP" ]; then
    TEXT="…${TEXT:$(( ${#TEXT} - TEXT_CAP ))}"
    TEXT=${TEXT#* }
  fi
  printf '%s' "$TEXT" > "$OUT.tmp" && mv -f "$OUT.tmp" "$OUT"
}

while :; do
  # Sleep in the background so a TERM interrupts the wait at once and the trap
  # (temp-dir removal) runs immediately instead of after the sleep finishes.
  sleep "$CHUNK" &
  SLEEPPID=$!
  wait "$SLEEPPID" 2>/dev/null
  SLEEPPID=""
  pid=$(cat "$RECPID_F" 2>/dev/null) || break
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null || break

  info=$(read_chunk) || continue
  set -- $info
  COMMIT=${1:-0}                # decode only audio after the last commit
  ok=${5:-0}
  [ "$ok" = "1" ] || continue   # near-silent or too short: nothing to show, no decode

  # The tail of what is already on screen becomes the decoder's prompt, so
  # chunk boundaries keep their context ("the Ryzen" instead of "the rise").
  prompt=""
  [ -n "$TEXT" ] && prompt=${TEXT: -200}

  nice -n 10 timeout "$DECODE_TIMEOUT" whisper-cli -m "$MODEL" -f "$WORK/chunk.wav" \
    -nt -t "$THREADS" ${prompt:+--prompt "$prompt"} > "$WORK/out.txt" 2>/dev/null &
  DECPID=$!
  wait "$DECPID" 2>/dev/null
  DECPID=""

  txt=$(tr -s '[:space:]' ' ' < "$WORK/out.txt" 2>/dev/null | sed 's/^ *//;s/ *$//')
  case "$txt" in
    ""|"["*"]"|"("*")"|"."|"...") continue ;;
  esac
  [ "$txt" = "$LAST" ] && continue
  case "$(printf '%s' "$txt" | tr '[:upper:]' '[:lower:]')" in
    "thank you."|"thanks for watching!"|"thanks for watching."|"bye."|"you") continue ;;
  esac
  LAST="$txt"
  append_text "$txt"
done

cleanup
