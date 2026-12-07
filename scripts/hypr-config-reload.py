#!/usr/bin/env python3
"""Keep the iPad headless layout repaired after Hyprland config reloads.

Hyprland's configreloaded event socket caused the compositor's command socket
to stop responding when this ran as a persistent listener. Poll the small
amount of state we need instead, and only invoke ipad-display when it drifted.
"""

import json
import os
import re
import subprocess
import time

HYPRCTL = "/run/current-system/sw/bin/hyprctl"
ENSURE = os.path.expanduser("~/bin/ipad-display")


def expected_mode():
    """Read the desired headless mode from the ipad-display script.

    Keeping the mode in one place avoids the repair loop that happens when
    this watcher and ipad-display disagree about the expected resolution.
    """
    try:
        with open(ENSURE) as fh:
            match = re.search(
                r'^MODE="(\d+)x(\d+)(?:@\d+)?"', fh.read(), re.MULTILINE
            )
        if match:
            return int(match.group(1)), int(match.group(2))
    except OSError:
        pass
    return 2360, 1640


MODE_WIDTH, MODE_HEIGHT = expected_mode()
POLL_SECONDS = 2
SETTLE_SECONDS = 2


def log(message):
    print(message, flush=True)


def run_json(*args, timeout=3):
    try:
        result = subprocess.run(
            [HYPRCTL, *args],
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if result.returncode != 0:
        return None
    try:
        return json.loads(result.stdout)
    except json.JSONDecodeError:
        return None


def layout_problem():
    monitors = run_json("monitors", "-j")
    if not monitors:
        return None

    heads = [m for m in monitors if m.get("name", "").startswith("HEADLESS")]
    if not heads:
        return None

    head = heads[-1]
    laptop = next(
        (m for m in monitors if not m.get("name", "").startswith("HEADLESS")),
        None,
    )
    if laptop is None:
        return None

    if head["width"] != MODE_WIDTH or head["height"] != MODE_HEIGHT:
        return f"{head['name']} is {head['width']}x{head['height']}"

    if abs(head["scale"] - laptop["scale"]) > 0.01:
        return f"{head['name']} scale {head['scale']} != laptop {laptop['scale']}"

    expected_x = laptop["x"] + laptop["width"] / laptop["scale"]
    if abs(head["x"] - expected_x) > 1.5:
        return f"{head['name']} x={head['x']} != expected {expected_x:.0f}"

    workspaces = run_json("workspaces", "-j")
    if workspaces is None:
        return None

    if not any(
        w.get("name") == "SD" and w.get("monitor") == head["name"]
        for w in workspaces
    ):
        return f"SD is not on {head['name']}"

    return None


def main():
    log("watching iPad headless layout")
    while True:
        try:
            problem = layout_problem()
            if problem:
                time.sleep(SETTLE_SECONDS)
                problem = layout_problem()
                if problem:
                    log(f"repairing: {problem}")
                    subprocess.run([ENSURE, "ensure"], check=False, timeout=30)
                    log("repair finished")
        except Exception as exc:
            log(f"check failed: {exc}")
        time.sleep(POLL_SECONDS)


if __name__ == "__main__":
    main()
