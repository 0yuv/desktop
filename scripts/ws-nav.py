#!/usr/bin/env python3
"""Walk the workspace strip [SD, 1, 2, 3, 4, 5, ...] across both outputs.

SD is a named workspace that lives on the iPad HEADLESS output. The built-in
Hyprland workspace swipe cannot cross monitors, so horizontal gestures call
this script instead. Usage: ws-nav left|right
"""

import json
import subprocess
import sys

HYPRCTL = "/run/current-system/sw/bin/hyprctl"


def hyprctl(*args: str) -> None:
    subprocess.run(
        [HYPRCTL, "dispatch", *args],
        check=False,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def monitors() -> list[dict]:
    try:
        return json.loads(subprocess.check_output([HYPRCTL, "monitors", "-j"]))
    except (subprocess.CalledProcessError, json.JSONDecodeError):
        return []


def main() -> int:
    direction = sys.argv[1] if len(sys.argv) > 1 else ""
    if direction not in {"left", "right"}:
        return 2

    outputs = monitors()
    if not outputs:
        return 1

    focused = next((m for m in outputs if m.get("focused")), None)
    if focused is None:
        return 1

    ipad_outputs = [m["name"] for m in outputs if m["name"].startswith("HEADLESS")]
    laptop_outputs = [m["name"] for m in outputs if not m["name"].startswith("HEADLESS")]
    ipad = ipad_outputs[-1] if ipad_outputs else None
    laptop = laptop_outputs[0] if laptop_outputs else None

    workspace = focused.get("activeWorkspace", {})
    workspace_id = int(workspace.get("id", 0))
    workspace_name = workspace.get("name", "")
    on_ipad = ipad is not None and focused.get("name") == ipad

    # SD is the leftmost entry, so swiping left there is a no-op.
    if on_ipad or workspace_name == "SD":
        if direction == "right" and laptop:
            hyprctl("focusmonitor", laptop)
            hyprctl("workspace", "1")
        return 0

    if direction == "left":
        if workspace_id == 1:
            if ipad:
                hyprctl("focusmonitor", ipad)
                hyprctl("workspace", "name:SD")
        elif workspace_id > 1:
            hyprctl("workspace", str(workspace_id - 1))
    else:
        if workspace_id > 0:
            hyprctl("workspace", str(workspace_id + 1))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
