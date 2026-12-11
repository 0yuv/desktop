#!/usr/bin/env python3
"""Generate the desktop's interface sound pack.

Sci-fi interface palette, not beeps: swept resonant noise (servo and air
movement), inharmonic metallic pings, short sub thumps, and a little air/space.
Design rules: no melodies, no musical intervals, nothing above ~7 kHz, a
downward pitch tendency, fast decay under 250 ms. Everything is deterministic:
rerun and the WAVs are byte-identical.

Usage: python3 scripts/gen-sounds.py [outdir]
"""

from __future__ import annotations

import sys
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 48_000
PEAK = 0.15
rng = np.random.default_rng(20261211)


# ---------------------------------------------------------------- primitives


def t_axis(dur: float) -> np.ndarray:
    return np.arange(int(dur * RATE)) / RATE


def adsr(n: int, attack: float, decay: float) -> np.ndarray:
    a = max(1, int(attack * RATE))
    d = max(1, int(decay * RATE))
    head = np.linspace(0.0, 1.0, min(a, n), endpoint=False)
    tail = np.exp(-np.linspace(0.0, 7.0, min(d, n - len(head))))
    out = np.concatenate([head, tail, np.zeros(max(0, n - len(head) - len(tail)))])
    return out[:n]


def band(sig: np.ndarray, lo: float, hi: float, order: int = 4) -> np.ndarray:
    lo = max(20.0, lo)
    hi = min(RATE / 2.0 - 200.0, hi)
    sos = butter(order, [lo, hi], btype="bandpass", fs=RATE, output="sos")
    return sosfilt(sos, sig)


def svf_sweep(dur: float, f_start: float, f_end: float, q: float = 3.5) -> np.ndarray:
    """Noise through a state-variable band-pass whose centre sweeps.

    This is the servo/air movement sound: no pitch, just moving resonance.
    """
    n = int(dur * RATE)
    x = rng.standard_normal(n)
    freqs = np.linspace(f_start, f_end, n)
    low = 0.0
    bandpass = 0.0
    out = np.zeros(n)
    damping = 1.0 / max(0.7, q)
    for i in range(n):
        f = 2.0 * np.sin(np.pi * min(freqs[i], RATE / 4.0) / RATE)
        high = x[i] - low - damping * bandpass
        bandpass += f * high
        low += f * bandpass
        out[i] = bandpass + 0.12 * high
    peak = np.max(np.abs(out)) + 1e-9
    return out / peak


def inharmonic_ping(f: float, dur: float, ratio: float = 1.41,
                    index: float = 1.8, detune_cents: float = 3.0) -> np.ndarray:
    """Metallic, slightly detuned ping (inharmonic FM, not a musical bell)."""
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    detune = 2 ** (detune_cents / 1200.0)
    mod_env = np.exp(-t * (5.0 / dur))
    mod = np.sin(2 * np.pi * f * ratio * t) * index * mod_env
    a = np.sin(2 * np.pi * f * t + mod)
    b = np.sin(2 * np.pi * f * detune * t + mod * 0.8)
    return (a + b) * 0.5 * adsr(n, 0.0015, dur * 0.9)


def sub_thump(f: float = 78.0, dur: float = 0.16) -> np.ndarray:
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    glide = f * (0.82 + 0.18 * np.exp(-t * 18.0))
    return np.sin(2 * np.pi * np.cumsum(glide) / RATE) * adsr(n, 0.002, dur * 0.9)


def air(dur: float, lo: float = 900.0, hi: float = 4200.0) -> np.ndarray:
    n = int(dur * RATE)
    return band(rng.standard_normal(n), lo, hi) * adsr(n, 0.008, dur * 0.9)


def mix(*parts: tuple[float, np.ndarray]) -> np.ndarray:
    length = max(int(at * RATE) + len(p) for at, p in parts)
    out = np.zeros(length)
    for at, p in parts:
        s = int(at * RATE)
        out[s:s + len(p)] += p
    return out


def space(x: np.ndarray) -> np.ndarray:
    """Two short delay taps, damped: a hangar, not a hall."""
    for delay, gain in ((0.017, 0.18), (0.029, 0.11)):
        d = int(delay * RATE)
        if 0 < d < len(x):
            x = x.copy()
            x[d:] += x[:-d] * gain
    return band(x, 80.0, 7000.0, order=2)


def finish(x: np.ndarray, gain: float = 1.0) -> np.ndarray:
    sos = butter(2, 7000.0, btype="lowpass", fs=RATE, output="sos")
    y = sosfilt(sos, x)
    y = np.tanh(y * 1.2) / np.tanh(1.2)
    peak = float(np.max(np.abs(y))) or 1.0
    return y / peak * gain


# -------------------------------------------------------------------- events


PACK: dict[str, np.ndarray] = {
    # A servo tick under the pointer: short resonance, no pitch.
    "workspace": finish(mix(
        (0.0, svf_sweep(0.035, 2600, 900, q=6.0) * 0.6),
        (0.0, sub_thump(110.0, 0.05) * 0.5),
    ), gain=0.5),

    # Open: resonance rising, with a metallic ping that decays immediately.
    "open": finish(mix(
        (0.0, svf_sweep(0.10, 600, 2600, q=4.0)),
        (0.012, inharmonic_ping(300.0, 0.12, ratio=1.41, index=1.4) * 0.5),
    )),

    # Close: the same servo, falling, with a lower ping.
    "close": finish(mix(
        (0.0, svf_sweep(0.10, 2600, 620, q=4.0)),
        (0.012, inharmonic_ping(210.0, 0.12, ratio=1.33, index=1.2) * 0.5),
    )),

    # Notification: one inorganic ping, no second note.
    "notification": finish(space(mix(
        (0.0, inharmonic_ping(740.0, 0.20, ratio=1.41, index=1.6)),
        (0.0, air(0.02, 2000, 5000) * 0.25),
    )), gain=0.9),

    # Error: two detuned sub pulses and a rasp, not a melody.
    "error": finish(mix(
        (0.0, sub_thump(96.0, 0.18) * 0.9),
        (0.0, sub_thump(103.0, 0.18) * 0.7),
        (0.0, band(rng.standard_normal(int(0.18 * RATE)), 180, 900)
         * adsr(int(0.18 * RATE), 0.002, 0.14) * 0.35),
    )),

    # Recording: a single servo click, up for start, down for stop.
    "record_start": finish(mix(
        (0.0, svf_sweep(0.07, 900, 2200, q=7.0)),
        (0.0, sub_thump(140.0, 0.06) * 0.4),
    )),
    "record_stop": finish(mix(
        (0.0, svf_sweep(0.07, 2200, 900, q=7.0)),
        (0.0, sub_thump(110.0, 0.07) * 0.45),
    )),

    # Lock: the hatch: sub thump and a metallic clunk.
    "lock": finish(space(mix(
        (0.0, sub_thump(72.0, 0.22)),
        (0.004, inharmonic_ping(180.0, 0.12, ratio=2.17, index=1.0) * 0.4),
        (0.0, air(0.03, 700, 2400) * 0.25),
    )), gain=0.95),

    # Unlock: air moving, resonance rising, no ping.
    "unlock": finish(space(mix(
        (0.0, svf_sweep(0.14, 500, 1800, q=3.0)),
        (0.02, air(0.10, 1200, 3600) * 0.35),
    )), gain=0.8),

    # Login: a long airy swell with a distant metallic seed.
    "startup": finish(space(mix(
        (0.0, svf_sweep(0.40, 260, 1400, q=2.5)),
        (0.06, air(0.34, 800, 4000) * 0.5),
        (0.20, inharmonic_ping(392.0, 0.26, ratio=1.41, index=0.9) * 0.25),
    )), gain=0.85),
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
