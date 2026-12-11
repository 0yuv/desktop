#!/usr/bin/env python3
"""Generate the desktop's interface sound pack.

A small synthesis toolkit rather than plain sine beeps: frequency-modulated
bells for tonal cues, band-passed noise transients for clicks, resonant chirps
for movement, a short feedback delay for space, and soft saturation so nothing
clips. Everything is deterministic: rerun and the WAVs are byte-identical.

Usage: python3 scripts/gen-sounds.py [outdir]
"""

from __future__ import annotations

import sys
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 48_000
PEAK = 0.16  # quiet by design

rng = np.random.default_rng(20261211)


# ---------------------------------------------------------------- primitives


def t_axis(dur: float) -> np.ndarray:
    return np.arange(int(dur * RATE)) / RATE


def env(n: int, attack: float = 0.003, release: float = 0.06,
        shape: str = "exp") -> np.ndarray:
    a = max(1, int(attack * RATE))
    r = max(1, int(release * RATE))
    head = np.linspace(0.0, 1.0, min(a, n), endpoint=False)
    if shape == "exp":
        tail = np.exp(-np.linspace(0.0, 6.0, min(r, n - len(head))))
    else:
        tail = np.linspace(1.0, 0.0, min(r, n - len(head)))
    out = np.concatenate([head, tail, np.zeros(max(0, n - len(head) - len(tail)))])
    return out[:n]


def sweep(f0: float, f1: float, dur: float) -> np.ndarray:
    """Phase-continuous frequency sweep."""
    n = int(dur * RATE)
    f = np.linspace(f0, f1, n)
    return np.sin(2 * np.pi * np.cumsum(f) / RATE)


def fm_bell(f: float, dur: float, ratio: float = 2.0, index: float = 2.4,
            attack: float = 0.002, release: float = 0.12) -> np.ndarray:
    """Carrier with an exponentially decaying modulator: a glassy bell."""
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    mod_env = np.exp(-t * (4.0 / dur))
    mod = np.sin(2 * np.pi * f * ratio * t) * index * mod_env
    car = np.sin(2 * np.pi * f * t + mod)
    # A quiet second harmonic keeps it from sounding like a test tone.
    car += 0.18 * np.sin(2 * np.pi * 2.0 * f * t + mod * 0.5)
    return car * env(n, attack, release)


def noise_tick(dur: float = 0.02, lo: float = 2500.0, hi: float = 9000.0,
               attack: float = 0.0005, release: float = 0.012) -> np.ndarray:
    n = int(dur * RATE)
    sos = butter(4, [lo, hi], btype="bandpass", fs=RATE, output="sos")
    x = sosfilt(sos, rng.standard_normal(n))
    return x / (np.max(np.abs(x)) + 1e-9) * env(n, attack, release)


def chirp(f0: float, f1: float, dur: float, q: float = 6.0,
          attack: float = 0.002, release: float = 0.09) -> np.ndarray:
    """Sweep through a resonant band: the classic interface 'whoop'."""
    n = int(dur * RATE)
    f = np.linspace(f0, f1, n)
    phase = np.cumsum(f) / RATE
    tone = np.sin(2 * np.pi * phase) + 0.25 * np.sin(4 * np.pi * phase)
    center = (f0 + f1) / 2.0
    bw = center / q
    lo = max(20.0, center - bw)
    hi = min(RATE / 2.0 - 200.0, center + bw)
    sos = butter(2, [lo, hi], btype="bandpass", fs=RATE, output="sos")
    return sosfilt(sos, tone) * env(n, attack, release)


def resonant_click(f: float, dur: float = 0.03, q: float = 14.0) -> np.ndarray:
    """Noise burst through a narrow band around f: a metallic tick."""
    n = int(dur * RATE)
    bw = max(60.0, f / q)
    lo = max(80.0, f - bw)
    hi = min(RATE / 2.0 - 200.0, f + bw)
    sos = butter(4, [lo, hi], btype="bandpass", fs=RATE, output="sos")
    y = sosfilt(sos, rng.standard_normal(n))
    return y / (np.max(np.abs(y)) + 1e-9) * env(n, 0.0005, 0.02)


def space(x: np.ndarray, delay: float = 0.023, feedback: float = 0.22) -> np.ndarray:
    """One short delay tap with feedback: enough room for a cockpit."""
    d = int(delay * RATE)
    out = x.copy()
    if 0 < d < len(x):
        tail = np.zeros_like(x)
        tail[d:] = x[:-d] * feedback
        out += tail
    sos = butter(2, 9000.0, btype="lowpass", fs=RATE, output="sos")
    return sosfilt(sos, out)


def mix(*parts: tuple[float, np.ndarray]) -> np.ndarray:
    length = max(int(at * RATE) + len(part) for at, part in parts)
    out = np.zeros(length)
    for at, part in parts:
        s = int(at * RATE)
        out[s:s + len(part)] += part
    return out


def finish(x: np.ndarray, gain: float = 1.0) -> np.ndarray:
    y = np.tanh(x * 1.4) / np.tanh(1.4)  # soft saturation
    peak = float(np.max(np.abs(y))) or 1.0
    return y / peak * gain


# -------------------------------------------------------------------- events


PACK: dict[str, np.ndarray] = {
    # Navigation is the quietest: a tiny glass tick, not a beep.
    "workspace": finish(mix(
        (0.0, noise_tick(0.018, 3000, 10000)),
        (0.0, chirp(1900, 1500, 0.05, q=9)),
    ), gain=0.55),

    # Open: a rising chirp with a click, the 'window arrives' cue.
    "open": finish(mix(
        (0.0, noise_tick(0.015, 2000, 8000)),
        (0.004, chirp(520, 940, 0.09, q=5)),
    )),

    # Close: the mirror image, falling.
    "close": finish(mix(
        (0.0, chirp(880, 460, 0.09, q=5)),
        (0.075, noise_tick(0.012, 1800, 6000)),
    )),

    # Notification: two soft bells, a fifth apart, the second quieter.
    "notification": finish(space(mix(
        (0.0, fm_bell(1046.5, 0.16, ratio=3.0, index=1.6) * 0.8),
        (0.085, fm_bell(1568.0, 0.20, ratio=2.0, index=1.2) * 0.55),
    ))),

    # Error: two close low tones beating against each other, with grit.
    "error": finish(mix(
        (0.0, np.sin(2 * np.pi * 180 * t_axis(0.16)) * env(int(0.16 * RATE), 0.004, 0.12) * 0.6),
        (0.0, np.sin(2 * np.pi * 193 * t_axis(0.16)) * env(int(0.16 * RATE), 0.004, 0.12) * 0.45),
        (0.0, noise_tick(0.04, 900, 3200) * 0.5),
        (0.01, resonant_click(1200, 0.05, q=8) * 0.5),
    )),

    # Recording: three metallic ticks, up for start, down for stop.
    "record_start": finish(mix(
        (0.000, resonant_click(1400)),
        (0.085, resonant_click(1800)),
        (0.170, resonant_click(2300)),
    )),
    "record_stop": finish(mix(
        (0.000, resonant_click(2300)),
        (0.085, resonant_click(1800)),
        (0.170, resonant_click(1400)),
    )),

    # Lock: a deep thump plus a bright click: the hatch closing.
    "lock": finish(space(mix(
        (0.0, fm_bell(98, 0.22, ratio=1.0, index=3.0, release=0.2)),
        (0.0, noise_tick(0.02, 1200, 5000) * 0.5),
    ))),

    # Unlock: rising, warm, brief.
    "unlock": finish(space(mix(
        (0.0, chirp(320, 760, 0.12, q=4)),
        (0.06, fm_bell(1520, 0.1, ratio=2.0, index=0.8) * 0.35),
    ))),

    # Login: a slow swell with a shimmer on top.
    "startup": finish(space(mix(
        (0.0, chirp(180, 620, 0.34, q=3, attack=0.03, release=0.25)),
        (0.12, fm_bell(1244.5, 0.22, ratio=2.0, index=1.0) * 0.3),
        (0.18, noise_tick(0.25, 4000, 12000, attack=0.06, release=0.18) * 0.12),
    ))),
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
        print(f"{out / (name + '.wav')}  {len(samples) / RATE * 1000:.0f} ms")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
