#!/usr/bin/env python3
"""Generate the desktop's interface sound pack.

Quiet, short, monochrome blips: a soft sine with a fast attack and an
exponential release, occasionally two-note or swept. Everything is synthesized
here, so the pack is CC0 and reproducible: rerun this script and the WAVs come
out byte-identical.

Usage: python3 scripts/gen-sounds.py [outdir]
"""

from __future__ import annotations

import math
import struct
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 48_000
PEAK = 0.18  # deliberately quiet; the player does not raise it


def env(n: int, attack_s: float = 0.004, release_s: float = 0.035) -> np.ndarray:
    attack = max(1, int(attack_s * RATE))
    release = max(1, int(release_s * RATE))
    a = np.linspace(0.0, 1.0, attack, endpoint=False)
    r = np.exp(-np.linspace(0.0, 5.0, min(release, n - attack)))
    tail = np.zeros(max(0, n - attack - len(r)))
    return np.concatenate([a, r, tail])[:n]


def tone(freq: float, dur: float, glide: float | None = None, gain: float = 1.0) -> np.ndarray:
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    if glide is None:
        phase = 2 * np.pi * freq * t
    else:
        f = np.linspace(freq, glide, n)
        phase = 2 * np.pi * np.cumsum(f) / RATE
    return np.sin(phase) * env(n) * gain


def silence(dur: float) -> np.ndarray:
    return np.zeros(int(dur * RATE))


def mix(*parts: tuple[float, np.ndarray]) -> np.ndarray:
    length = max(int(delay_s * RATE) + len(part) for delay_s, part in parts)
    total = np.zeros(length)
    for delay_s, part in parts:
        start = int(delay_s * RATE)
        total[start:start + len(part)] += part
    return total


PACK: dict[str, np.ndarray] = {
    # navigation: the quietest of the set
    "workspace": tone(2200, 0.045, glide=1500, gain=0.55),
    "open": mix((0.0, tone(660, 0.06)), (0.055, tone(880, 0.07, gain=0.8))),
    "close": mix((0.0, tone(880, 0.05, gain=0.8)), (0.045, tone(540, 0.07))),
    "notification": mix((0.0, tone(1320, 0.03, gain=0.7)), (0.05, tone(1760, 0.04, gain=0.6))),
    "error": tone(180, 0.09, glide=140, gain=0.9),
    "record_start": mix((0.0, tone(990, 0.02)), (0.07, tone(990, 0.02)), (0.14, tone(1320, 0.03))),
    "record_stop": mix((0.0, tone(1320, 0.02)), (0.07, tone(990, 0.02)), (0.14, tone(660, 0.03))),
    "lock": mix((0.0, tone(110, 0.14, gain=1.0)), (0.01, tone(2200, 0.01, gain=0.25))),
    "unlock": tone(440, 0.09, glide=700, gain=0.8),
    "startup": tone(220, 0.22, glide=660, gain=0.7),
}


def write_wav(path: Path, samples: np.ndarray) -> None:
    peak = float(np.max(np.abs(samples))) or 1.0
    scaled = (samples / peak * PEAK * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(scaled.tobytes())


def main(argv: list[str]) -> int:
    out = Path(argv[0]) if argv else Path(__file__).resolve().parent.parent / "sounds"
    out.mkdir(parents=True, exist_ok=True)
    for name, samples in PACK.items():
        write_wav(out / f"{name}.wav", samples)
        print(f"{out / (name + '.wav')}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
