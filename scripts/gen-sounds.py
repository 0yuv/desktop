#!/usr/bin/env python3
"""Generate the desktop's interface sound pack.

Sharp, subtle, electronic cues: short digital ticks and metallic blips, the kind of
sound a suit's HUD makes. No noise sweeps, no whooshes, no melodies, no reverb wash.
Every event is 25-150 ms, band-limited to roughly 300 Hz - 9 kHz, and quiet.

Deterministic: rerun and the WAVs are byte-identical.

Usage: python3 scripts/gen-sounds.py [outdir]
"""

from __future__ import annotations

import sys
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 48_000
PEAK = 0.12
rng = np.random.default_rng(20261212)


# ---------------------------------------------------------------- primitives


def t_axis(dur: float) -> np.ndarray:
    return np.arange(int(dur * RATE)) / RATE


def decay_env(n: int, attack: float, tau: float) -> np.ndarray:
    """Very fast attack, exponential decay; tau in seconds."""
    t = np.arange(n) / RATE
    a = max(1, int(attack * RATE))
    env = np.exp(-t / max(tau, 1e-4))
    env[: min(a, n)] *= np.linspace(0.0, 1.0, min(a, n))
    return env


def band(sig: np.ndarray, lo: float, hi: float, order: int = 4) -> np.ndarray:
    lo = max(20.0, lo)
    hi = min(RATE / 2.0 - 200.0, hi)
    sos = butter(order, [lo, hi], btype="bandpass", fs=RATE, output="sos")
    return sosfilt(sos, sig)


def lowpass(sig: np.ndarray, cutoff: float = 9000.0, order: int = 2) -> np.ndarray:
    sos = butter(order, cutoff, btype="lowpass", fs=RATE, output="sos")
    return sosfilt(sos, sig)


def click(dur: float = 0.004, lo: float = 1800.0, hi: float = 7000.0) -> np.ndarray:
    """A single crisp transient, no tail: the 'tick' under a control."""
    n = int(dur * RATE)
    noise = rng.standard_normal(n) * decay_env(n, 0.0002, dur * 0.35)
    return band(noise, lo, hi)


def blip(freq: float, dur: float, *,
         bend: float = 1.0, tau: float | None = None,
         square: float = 0.35, detune: float = 4.0) -> np.ndarray:
    """A short digital tone with a fast pitch settle.

    `bend` multiplies the frequency at the start (1.0 = flat); it settles to 1.0
    within a couple of milliseconds, which reads as a 'blip' rather than a note.
    """
    n = int(dur * RATE)
    t = t_axis(dur)
    glide = freq * (1.0 + (bend - 1.0) * np.exp(-t / 0.004))
    phase = np.cumsum(glide) / RATE
    tone = np.sin(2 * np.pi * phase)
    if square > 0.0:
        # An odd harmonic, not a raw square: electronic without the game-sound edge.
        tone = (1.0 - square) * tone + square * np.sin(2 * np.pi * phase * 3.0) * 0.33
    if detune:
        cents = 2 ** (detune / 1200.0)
        tone = 0.5 * tone + 0.5 * np.sin(2 * np.pi * phase * cents)
    env = decay_env(n, 0.0005, tau if tau is not None else dur * 0.30)
    return tone * env


def metal(freq: float, dur: float, *, ratio: float = 2.41, index: float = 0.9) -> np.ndarray:
    """Inharmonic two-operator ping: metallic, not musical."""
    n = int(dur * RATE)
    t = t_axis(dur)
    mod = np.sin(2 * np.pi * freq * ratio * t) * index * np.exp(-t / (dur * 0.4))
    tone = np.sin(2 * np.pi * freq * t + mod)
    return tone * decay_env(n, 0.0004, dur * 0.28)


def thump(freq: float = 92.0, dur: float = 0.055) -> np.ndarray:
    n = int(dur * RATE)
    t = t_axis(dur)
    glide = freq * (1.0 + 0.10 * np.exp(-t / 0.01))
    return np.sin(2 * np.pi * np.cumsum(glide) / RATE) * decay_env(n, 0.0008, dur * 0.45)


def mix(*parts: tuple[float, np.ndarray]) -> np.ndarray:
    length = max(int(at * RATE) + len(p) for at, p in parts)
    out = np.zeros(length)
    for at, p in parts:
        s = int(at * RATE)
        out[s:s + len(p)] += p
    return out


def finish(x: np.ndarray, gain: float = 1.0) -> np.ndarray:
    y = lowpass(x, 9000.0)
    y = np.tanh(y * 1.1) / np.tanh(1.1)
    peak = float(np.max(np.abs(y))) or 1.0
    return y / peak * gain


# -------------------------------------------------------------------- events


PACK: dict[str, np.ndarray] = {
    # Navigation: one crisp tick, barely there.
    "workspace": finish(mix(
        (0.0, click(0.003, 2200.0, 8000.0) * 0.8),
        (0.0, blip(1900.0, 0.020, bend=1.12, tau=0.006) * 0.35),
    ), gain=0.42),

    # Open: a dry up-blip with a metallic edge.
    "open": finish(mix(
        (0.0, click(0.003, 2000.0, 7000.0) * 0.7),
        (0.002, blip(1180.0, 0.055, bend=1.35, tau=0.018) * 0.6),
        (0.004, metal(2360.0, 0.045, ratio=2.41, index=0.6) * 0.25),
    )),

    # Close: the same idea, downward and lower.
    "close": finish(mix(
        (0.0, click(0.003, 1500.0, 6000.0) * 0.6),
        (0.002, blip(760.0, 0.055, bend=1.18, tau=0.016) * 0.55),
        (0.003, metal(1520.0, 0.040, ratio=2.23, index=0.5) * 0.2),
    )),

    # Notification: one bright, dry ping. No second note.
    "notification": finish(mix(
        (0.0, metal(2480.0, 0.110, ratio=2.71, index=0.8) * 0.8),
        (0.0, click(0.002, 3000.0, 9000.0) * 0.35),
    ), gain=0.75),

    # Error: two clipped low ticks, not a melody.
    "error": finish(mix(
        (0.0, thump(140.0, 0.045) * 0.8),
        (0.0, blip(220.0, 0.035, bend=1.10, tau=0.010, square=0.6) * 0.5),
        (0.075, thump(120.0, 0.045) * 0.6),
        (0.075, blip(196.0, 0.035, bend=1.08, tau=0.010, square=0.6) * 0.4),
    )),

    # Recording: a short digital tick, up for start, down for stop.
    "record_start": finish(mix(
        (0.0, click(0.003, 2500.0, 8000.0) * 0.7),
        (0.002, blip(1500.0, 0.040, bend=1.45, tau=0.012) * 0.5),
    ), gain=0.6),
    "record_stop": finish(mix(
        (0.0, click(0.003, 1800.0, 7000.0) * 0.6),
        (0.002, blip(900.0, 0.040, bend=1.25, tau=0.012) * 0.5),
    ), gain=0.6),

    # Lock: a low thunk plus a hard metallic tick (the hatch).
    "lock": finish(mix(
        (0.0, thump(78.0, 0.075) * 0.9),
        (0.002, metal(620.0, 0.060, ratio=3.11, index=1.1) * 0.4),
        (0.0, click(0.004, 900.0, 4500.0) * 0.45),
    ), gain=0.8),

    # Unlock: one clean rising blip, no sweep noise.
    "unlock": finish(mix(
        (0.0, blip(980.0, 0.070, bend=1.30, tau=0.020) * 0.6),
        (0.003, metal(1960.0, 0.050, ratio=2.41, index=0.5) * 0.25),
    ), gain=0.65),

    # Pointer: the smallest possible sharp tick. A control acknowledging the press.
    "click": finish(mix(
        (0.0, click(0.002, 2600.0, 9000.0) * 0.9),
        (0.0, blip(2600.0, 0.012, bend=1.08, tau=0.004, square=0.2) * 0.25),
    ), gain=0.30),

    # Return/activate: a slightly brighter, short confirmation.
    "return": finish(mix(
        (0.0, click(0.002, 1800.0, 8000.0) * 0.7),
        (0.002, blip(1320.0, 0.030, bend=1.22, tau=0.009) * 0.5),
        (0.004, metal(2640.0, 0.020, ratio=2.41, index=0.4) * 0.2),
    ), gain=0.40),

    # Login: a single short blip, no swell.
    "startup": finish(mix(
        (0.0, blip(660.0, 0.09, bend=1.22, tau=0.028) * 0.6),
        (0.010, metal(1320.0, 0.09, ratio=2.41, index=0.7) * 0.3),
        (0.0, click(0.003, 1200.0, 6000.0) * 0.25),
    ), gain=0.6),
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
        write_wav(out / (name + ".wav"), samples)
        print(f"{out / (name + '.wav')}  {len(samples) / RATE * 1000:.0f} ms")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
