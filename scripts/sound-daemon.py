#!/usr/bin/env python3
"""sound-daemon: play interface sounds from Hyprland's event socket.

Listens on $XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock and
fires `sound <event>` for a small set of events. The player owns the mute state,
so this daemon never needs to know about it. Reconnects if Hyprland restarts.

Mapping:
    workspace>>       -> workspace
    openwindow>>      -> open
    closewindow>>     -> close
    fullscreen>>0     -> exit fullscreen sound?  no; skipped deliberately
"""

from __future__ import annotations

import os
import socket
import subprocess
import sys
import time
from pathlib import Path

THROTTLE_S = 0.06
MAP = {
    "workspace": "workspace",
    "openwindow": "open",
    "closewindow": "close",
}


def socket_path() -> Path:
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
    sig = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", "")
    return runtime / "hypr" / sig / ".socket2.sock"


def play(event: str) -> None:
    subprocess.Popen(
        ["sound", event],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def main() -> int:
    last: dict[str, float] = {}
    path = socket_path()
    if not path.exists():
        print(f"sound-daemon: no event socket at {path}", file=sys.stderr)
        return 1

    while True:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.connect(str(path))
                with s.makefile("r", encoding="utf-8", errors="replace") as f:
                    for line in f:
                        kind, _, payload = line.strip().partition(">>")
                        event = MAP.get(kind)
                        if not event:
                            continue
                        # Deep links and moves can fire in bursts; one blip per event.
                        now = time.monotonic()
                        if now - last.get(event, 0.0) < THROTTLE_S:
                            continue
                        last[event] = now
                        play(event)
        except (ConnectionError, OSError):
            # Hyprland restarting or the socket vanished; wait and reattach.
            time.sleep(1.0)
            path = socket_path()
            if not path.exists():
                time.sleep(2.0)


if __name__ == "__main__":
    sys.exit(main())
