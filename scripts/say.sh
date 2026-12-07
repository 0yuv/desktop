#!/usr/bin/env bash
# say: on-demand Kokoro TTS (af_heart). No daemon — synth, play, exit.
# Project lives in ~/dev/yore/say; models + venv in ~/.local/share/kokoro.
# Usage: say [options] <text> | echo text | say

set -euo pipefail
export PATH="/home/yuv/.nix-profile/bin:/run/current-system/sw/bin:/usr/bin:/bin"

KOKORO_DIR="$HOME/.local/share/kokoro"
VENV_PY="$KOKORO_DIR/.venv/bin/python"

if [[ ! -x $VENV_PY ]]; then
  echo "say: venv missing at $VENV_PY (see ~/dev/yore/say/README.md)" >&2
  exit 1
fi

# nix-ld provides libstdc++ for the venv's numpy/onnxruntime; espeak-ng
# (phonemizer backend) resolves from the system path via nix-shell below.
export LD_LIBRARY_PATH="/run/current-system/sw/share/nix-ld/lib:${LD_LIBRARY_PATH:-}"

# OMP capped so Brave / terminals / Sunshine stay usable during synth.
export OMP_NUM_THREADS="${OMP_NUM_THREADS:-3}"

exec nice -n 10 nix-shell -p espeak-ng --run "$VENV_PY $HOME/dev/yore/say/say.py $*"
