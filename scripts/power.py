#!/usr/bin/env python3
"""power: the desktop's battery saver and measurement tool.

Two jobs:

  save mode    flip the expensive, user-space levers (animations, blur, shadows,
               brightness) and optionally pause the always-on watchers, remembering
               exactly what was on so `save off` restores it.
  measurement  sample real battery draw for a window of time, label it, and compare
               two windows. The 20% target is only a claim once `power compare`
               shows it on this machine.

Nothing here needs root. Levers that do (platform profile, Wi-Fi power save,
governor) are printed by `power levers` for a deliberate one-off.

State:  ~/.local/state/power/save.json
Data:   ~/.local/share/power/measurements.jsonl
"""

from __future__ import annotations

import argparse
import json
import statistics
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

STATE = Path.home() / ".local/state/power/save.json"
DATA = Path.home() / ".local/share/power/measurements.jsonl"
POWER_SUPPLY = Path("/sys/class/power_supply")
BACKLIGHT = Path("/sys/class/backlight")
DEEP_SERVICES = ["quickshell", "sound-daemon", "yore-watch"]
LEVERS = {
    "animations:enabled": ("animations", "false", "true"),
    "decoration:blur:enabled": ("blur", "false", "true"),
    "decoration:shadow:enabled": ("shadows", "false", "true"),
}


# ------------------------------------------------------------------ helpers


def sh(cmd: list[str], timeout: float = 3.0) -> str:
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return ""
    return out.stdout.strip()


def load1() -> float | None:
    try:
        return float(Path("/proc/loadavg").read_text().split()[0])
    except (OSError, ValueError, IndexError):
        return None


def read_int(path: Path) -> int | None:
    try:
        return int(path.read_text().strip())
    except (OSError, ValueError):
        return None


def battery() -> dict | None:
    for entry in sorted(POWER_SUPPLY.glob("BAT*")):
        capacity = read_int(entry / "capacity")
        if capacity is None:
            continue
        status = (entry / "status").read_text().strip() if (entry / "status").exists() else "?"
        power_uw = read_int(entry / "power_now")
        if power_uw is None:
            current = read_int(entry / "current_now") or 0
            voltage = read_int(entry / "voltage_now") or 0
            power_uw = abs(current) * voltage / 1e6
        # Pack energy for a runtime estimate: energy_full, else charge x voltage.
        energy_wh = None
        energy_full = read_int(entry / "energy_full")
        if energy_full:
            energy_wh = energy_full / 1e6
        else:
            charge_full = read_int(entry / "charge_full")
            voltage = read_int(entry / "voltage_now")
            if charge_full and voltage:
                energy_wh = charge_full * voltage / 1e12
        return {
            "name": entry.name,
            "capacity": capacity,
            "status": status,
            "power_w": round(power_uw / 1e6, 3),
            "charge_uah": (read_int(entry / "charge_now")
                           if (entry / "charge_now").exists()
                           else read_int(entry / "energy_now")),
            "voltage_uv": read_int(entry / "voltage_now"),
            "energy_wh": round(energy_wh, 2) if energy_wh else None,
        }
    return None


def ac_online() -> bool:
    for name in ("AC", "ACAD", "ADP1"):
        online = read_int(POWER_SUPPLY / name / "online")
        if online is not None:
            return online > 0
    return False


def brightness() -> tuple[int | None, int | None]:
    for entry in sorted(BACKLIGHT.glob("*")):
        value = read_int(entry / "brightness")
        maximum = read_int(entry / "max_brightness")
        if value is not None and maximum:
            return value, maximum
    return None, None


def set_brightness(value: int) -> bool:
    result = subprocess.run(["brightnessctl", "set", str(value)], capture_output=True)
    return result.returncode == 0


def get_option(name: str) -> int | None:
    raw = sh(["hyprctl", "getoption", name, "-j"])
    try:
        data = json.loads(raw)
    except (json.JSONDecodeError, TypeError):
        return None
    for key in ("int", "value"):
        if isinstance(data.get(key), int):
            return data[key]
    return None


def set_keyword(name: str, value: str) -> bool:
    return subprocess.run(
        ["hyprctl", "keyword", name, value], capture_output=True
    ).returncode == 0


def service_active(name: str) -> bool:
    return sh(["systemctl", "--user", "is-active", name]) == "active"


def load_state() -> dict:
    try:
        return json.loads(STATE.read_text())
    except (OSError, json.JSONDecodeError):
        return {}


def save_state(state: dict) -> None:
    STATE.parent.mkdir(parents=True, exist_ok=True)
    STATE.write_text(json.dumps(state, indent=2) + "\n")


# -------------------------------------------------------------------- save


def save_on(deep: bool) -> int:
    state = load_state()
    if state.get("active"):
        print("save mode already on")
        return 0

    state = {"active": True, "since": datetime.now(timezone.utc).isoformat(), "levers": {}}
    for option, (label, off_value, _on_value) in LEVERS.items():
        before = get_option(option)
        state["levers"][label] = {"option": option, "was": before}
        set_keyword(option, off_value)

    value, maximum = brightness()
    if value is not None and maximum:
        target = max(1, int(maximum * 0.30))
        state["brightness"] = {"was": value, "max": maximum}
        if value > target:
            set_brightness(target)

    if deep:
        paused = [name for name in DEEP_SERVICES if service_active(name)]
        for name in paused:
            subprocess.run(["systemctl", "--user", "stop", name], capture_output=True)
        state["paused_services"] = paused

    save_state(state)
    print("save mode on" + (" (deep)" if deep else ""))
    return 0


def save_off() -> int:
    state = load_state()
    if not state.get("active"):
        print("save mode is not on")
        return 0

    for label, lever in (state.get("levers") or {}).items():
        was = lever.get("was")
        if was is None:
            continue
        set_keyword(lever["option"], "true" if was else "false")

    brightness_was = (state.get("brightness") or {}).get("was")
    if brightness_was is not None:
        set_brightness(brightness_was)

    for name in state.get("paused_services") or []:
        subprocess.run(["systemctl", "--user", "start", name], capture_output=True)

    STATE.unlink(missing_ok=True)
    print("save mode off (levers restored)")
    return 0


# --------------------------------------------------------------- measurement


def sample_window(seconds: float, interval: float = 5.0) -> list[float]:
    watts: list[float] = []
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        bat = battery()
        if bat and bat["status"] == "Discharging":
            watts.append(bat["power_w"])
        time.sleep(min(interval, max(0.0, deadline - time.monotonic())))
    return watts


def window(seconds: float, interval: float = 5.0) -> dict:
    """One measurement window: instantaneous watts plus integrated energy.

    The integrated figure is the honest one: charge lost times voltage over the
    elapsed time. Instantaneous readings swing with a single process starting.
    """
    started = time.monotonic()
    first = battery()
    watts: list[float] = []
    deadline = started + seconds
    while time.monotonic() < deadline:
        bat = battery()
        if bat and bat["status"] == "Discharging":
            watts.append(bat["power_w"])
        time.sleep(min(interval, max(0.0, deadline - time.monotonic())))
    last = battery()
    elapsed = max(0.001, time.monotonic() - started)
    integrated = None
    if first and last and first.get("charge_uah") and last.get("charge_uah"):
        consumed = first["charge_uah"] - last["charge_uah"]
        volts = ((first.get("voltage_uv") or 0) + (last.get("voltage_uv") or 0)) / 2 / 1e6
        if consumed > 0 and volts > 0:
            integrated = round(consumed / 1e6 * volts / (elapsed / 3600), 2)
    return {
        "wall_s": round(elapsed, 1),
        "samples": len(watts),
        "avg_w": round(statistics.fmean(watts), 2) if watts else None,
        "median_w": round(statistics.median(watts), 2) if watts else None,
        "min_w": min(watts) if watts else None,
        "max_w": max(watts) if watts else None,
        "integrated_w": integrated,
        "load1": load1(),
        "capacity": (last or {}).get("capacity"),
        "energy_wh": (last or {}).get("energy_wh"),
    }


def summarize(watts: list[float], seconds: float, capacity_delta: int | None,
              energy_wh: float | None = None) -> dict:
    if not watts:
        return {"samples": 0}
    avg = statistics.fmean(watts)
    return {
        "samples": len(watts),
        "seconds": seconds,
        "avg_w": round(avg, 2),
        "median_w": round(statistics.median(watts), 2),
        "min_w": round(min(watts), 2),
        "max_w": round(max(watts), 2),
        "capacity_delta": capacity_delta,
        "est_runtime_h": round(energy_wh / avg, 1) if avg and energy_wh else None,
    }


def record(label: str, result: dict) -> None:
    entry = {
        "ts": datetime.now(timezone.utc).isoformat(),
        "label": label,
        **result,
    }
    DATA.parent.mkdir(parents=True, exist_ok=True)
    with DATA.open("a") as fh:
        fh.write(json.dumps(entry) + "\n")


def delta_pct(before: float, after: float) -> float:
    """Percent less power the later window draws (positive = saving)."""
    if not before:
        return 0.0
    return (before - after) / before * 100


def ab(seconds: float, deep: bool, cycles: int = 1) -> int:
    """Alternate baseline and save windows, then compare integrated draw.

    Alternating cancels slow drift (background load, thermal state); the median
    of each condition is reported. Aborts if wall power returns mid-run.
    """
    if ac_online():
        print("on wall power; unplug for the A/B", file=sys.stderr)
        return 2
    if load_state().get("active"):
        save_off()

    rows: dict[str, list[dict]] = {"baseline": [], "save": []}
    for cycle in range(cycles):
        if ac_online():
            print("wall power returned; aborting", file=sys.stderr)
            return 3
        base = window(seconds)
        rows["baseline"].append(base)
        record("baseline", base)
        save_on(deep)
        try:
            saved = window(seconds)
        finally:
            save_off()
        rows["save"].append(saved)
        record("save", saved)

    def representative(condition: str) -> float | None:
        values = [r["integrated_w"] for r in rows[condition] if r.get("integrated_w")]
        if not values:
            return None
        return statistics.median(values)

    base_w = representative("baseline")
    save_w = representative("save")
    if base_w is None or save_w is None:
        print("no complete energy windows captured", file=sys.stderr)
        return 1
    drop = delta_pct(base_w, save_w)
    print(f"baseline   {base_w:>6} W integrated ({len(rows['baseline'])} windows)")
    print(f"save mode  {save_w:>6} W integrated ({len(rows['save'])} windows)")
    print(f"delta      {drop:+.1f}%  (target 20%)")
    print("target met" if drop >= 20 else "target not met yet")
    return 0


def measure(label: str, seconds: float, allow_ac: bool) -> int:
    if ac_online() and not allow_ac:
        print("on wall power; unplug or pass --allow-ac", file=sys.stderr)
        return 2
    first = battery()
    watts = sample_window(seconds)
    last = battery()
    delta = None
    if first and last:
        delta = first["capacity"] - last["capacity"]
    result = summarize(watts, seconds, delta,
                       (last or {}).get("energy_wh"))
    if not result.get("samples"):
        print("no discharging samples captured", file=sys.stderr)
        return 1
    record(label, result)
    print(
        f"{label}: {result['avg_w']} W average over {result['samples']} samples "
        f"({result['min_w']}-{result['max_w']} W), capacity {delta if delta is not None else '—'}%"
    )
    return 0


def compare() -> int:
    try:
        rows = [json.loads(line) for line in DATA.read_text().splitlines() if line.strip()]
    except (OSError, json.JSONDecodeError):
        rows = []
    rows = [r for r in rows if r.get("samples")]
    if len(rows) < 2:
        print("need two measurements; run `power measure --label baseline` first")
        return 1
    a, b = rows[-2], rows[-1]
    drop = (a["avg_w"] - b["avg_w"]) / a["avg_w"] * 100 if a["avg_w"] else 0
    print(f"{a['label']:<16} {a['avg_w']:>6} W  ({a['ts'][:16]})")
    print(f"{b['label']:<16} {b['avg_w']:>6} W  ({b['ts'][:16]})")
    print(f"delta: {drop:+.1f}% (positive means the later window draws less)")
    return 0


# ------------------------------------------------------------------- status


def status() -> int:
    bat = battery()
    value, maximum = brightness()
    state = load_state()
    print(f"save mode: {'on' if state.get('active') else 'off'}")
    if bat:
        print(f"battery:   {bat['capacity']}% {bat['status']} · {bat['power_w']} W")
    else:
        print("battery:   not found")
    print(f"wall:      {'online' if ac_online() else 'on battery'}")
    if value is not None and maximum:
        print(f"brightness: {round(value / maximum * 100)}%")
    governor = ""
    for path in Path("/sys/devices/system/cpu").glob("cpu[0-9]*/cpufreq/scaling_governor"):
        governor = path.read_text().strip()
        break
    if governor:
        print(f"governor:  {governor}")
    for option, (label, _off, _on) in LEVERS.items():
        current = get_option(option)
        if current is not None:
            print(f"{label + ':':<11}{'on' if current else 'off'}")
    paused = state.get("paused_services") or []
    if paused:
        print(f"paused:    {', '.join(paused)}")
    return 0


def levers() -> int:
    print("user-space levers applied by `power save on`:")
    for option, (label, _off, _on) in LEVERS.items():
        print(f"  {label:<10} hyprctl keyword {option} false")
    print("  brightness 30% of maximum (restored on off)")
    print("  --deep      also pause: " + ", ".join(DEEP_SERVICES))
    print()
    print("root-only levers (apply deliberately, not by this tool):")
    print("  platform profile  echo low-power | sudo tee /sys/firmware/acpi/platform_profile")
    print("  Wi-Fi power save  sudo iw dev wlan0 set power_save on")
    print("  CPU governor      echo powersave | sudo tee /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor")
    return 0


# ---------------------------------------------------------------------- cli


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(prog="power")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("status")
    sub.add_parser("levers")
    sub.add_parser("compare")
    sp = sub.add_parser("save")
    sp.add_argument("state", choices=["on", "off", "toggle"])
    sp.add_argument("--deep", action="store_true")
    sp = sub.add_parser("measure")
    sp.add_argument("--label", default="current")
    sp.add_argument("--seconds", type=float, default=60.0)
    sp.add_argument("--allow-ac", action="store_true")
    sp = sub.add_parser("ab")
    sp.add_argument("--seconds", type=float, default=120.0)
    sp.add_argument("--cycles", type=int, default=2)
    sp.add_argument("--deep", action="store_true")
    args = ap.parse_args(argv)

    if args.cmd == "status":
        return status()
    if args.cmd == "levers":
        return levers()
    if args.cmd == "compare":
        return compare()
    if args.cmd == "save":
        if args.state == "on":
            return save_on(args.deep)
        if args.state == "off":
            return save_off()
        return save_off() if load_state().get("active") else save_on(args.deep)
    if args.cmd == "measure":
        return measure(args.label, args.seconds, args.allow_ac)
    if args.cmd == "ab":
        return ab(args.seconds, args.deep, args.cycles)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
