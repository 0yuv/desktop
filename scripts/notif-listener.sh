#!/usr/bin/env nix-shell
#!nix-shell -i python3 -p "python3.withPackages (ps: [ps.dbus-python ps.pygobject3])"
"""notif-listener: single owner of org.freedesktop.Notifications on the session bus.

Stores every notification in ~/.cache/notifs.json (active queue) + appends to
~/syncthing/logs/notifs.jsonl (synced log). Writes ~/.cache/notif-state.json
(latest summary + unread count) for the waybar custom/notif-preview module and
pokes waybar with SIGRTMIN+8 on every update.

Implements the full org.freedesktop.Notifications interface via dbus-python:
Notify / CloseNotification / GetCapabilities / GetServerInformation plus
NotificationClosed + ActionInvoked signals. DND flag at ~/.cache/notif-dnd,
battery-low local alerts, pw-play sound (skipped under DND).
"""
import json
import os
import signal
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

HOME = os.path.expanduser("~")
CACHE = os.path.join(HOME, ".cache")
ACTIVE_F = os.path.join(CACHE, "notifs.json")
STATE_F = os.path.join(CACHE, "notif-state.json")
DND_F = os.path.join(CACHE, "notif-dnd")
LOG_F = os.path.join(HOME, "syncthing", "logs", "notifs.jsonl")
SOUND = os.path.join(HOME, ".local", "share", "sounds", "notif.wav")
BUS_NAME = "org.freedesktop.Notifications"
OBJ_PATH = "/org/freedesktop/Notifications"

lock = threading.Lock()
active = []
next_id = 1
MAX_ACTIVE = 30
TRANSIENT_SUMMARIES = {"Volume", "Brightness", "Clipboard"}
TRANSIENT_APPS = {"notify-send"}


def is_transient(app, summary, hints):
    try:
        if hints.get("transient"):
            return True
    except (AttributeError, TypeError):
        pass
    return summary in TRANSIENT_SUMMARIES


def load_active():
    global active, next_id
    try:
        with open(ACTIVE_F) as f:
            active = json.load(f)
        if active:
            next_id = max(n["id"] for n in active) + 1
    except (OSError, ValueError):
        active = []


def save_active():
    tmp = ACTIVE_F + ".tmp"
    with open(tmp, "w") as f:
        json.dump(active, f)
    os.replace(tmp, ACTIVE_F)


def dnd_on():
    return os.path.exists(DND_F)


def write_state():
    with lock:
        latest = active[-1] if active else None
        state = {"count": len(active),
                 "latest": (latest["summary"] if latest else ""),
                 "dnd": dnd_on()}
    tmp = STATE_F + ".tmp"
    with open(tmp, "w") as f:
        json.dump(state, f)
    os.replace(tmp, STATE_F)
    try:
        out = subprocess.run(["pgrep", "-x", "waybar"],
                             capture_output=True, text=True)
        for pid in out.stdout.split():
            os.kill(int(pid), signal.SIGRTMIN + 8)
    except (OSError, ValueError, subprocess.SubprocessError):
        pass


def log_event(kind, n):
    try:
        os.makedirs(os.path.dirname(LOG_F), exist_ok=True)
        entry = {"ts": datetime.now(timezone.utc).isoformat(),
                 "event": kind, **n}
        with open(LOG_F, "a") as f:
            f.write(json.dumps(entry) + "\n")
    except OSError as e:
        print(f"log failed: {e}", flush=True)


def play_sound():
    if dnd_on() or not os.path.exists(SOUND):
        return
    try:
        subprocess.Popen(["pw-play", SOUND],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        pass


class Listener(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, OBJ_PATH)

    @dbus.service.method(BUS_NAME,
                         in_signature="susssasa{sv}i", out_signature="u")
    def Notify(self, app, replaces, icon, summary, body, actions, hints,
               expire):
        global next_id
        app, summary, body = str(app), str(summary), str(body)
        hints = {str(k): v for k, v in dict(hints).items()}
        if is_transient(app, summary, hints):
            return dbus.UInt32(0)
        with lock:
            if int(replaces) != 0:
                for n in active:
                    if n["id"] == int(replaces):
                        n.update({"app": app, "summary": summary,
                                  "body": body,
                                  "actions": [str(a) for a in actions],
                                  "ts": datetime.now(timezone.utc).isoformat()})
                        save_active()
                        log_event("replaced", n)
                        write_state()
                        return dbus.UInt32(n["id"])
            nid = next_id
            next_id += 1
            n = {"id": nid, "app": app, "summary": summary,
                 "body": body, "actions": [str(a) for a in actions],
                 "ts": datetime.now(timezone.utc).isoformat()}
            active.append(n)
            while len(active) > MAX_ACTIVE:
                dropped = active.pop(0)
                log_event("dropped-cap", dropped)
            save_active()
        log_event("notified", n)
        play_sound()
        write_state()
        print(f"notified [{nid}] {app}: {summary}", flush=True)
        return dbus.UInt32(nid)

    @dbus.service.method(BUS_NAME, in_signature="u", out_signature="")
    def CloseNotification(self, nid):
        self.close_id(int(nid), 3)

    @dbus.service.method(BUS_NAME, in_signature="", out_signature="as")
    def GetCapabilities(self):
        return ["actions", "body", "persistence"]

    @dbus.service.method(BUS_NAME, in_signature="", out_signature="ssss")
    def GetServerInformation(self):
        return ("notif-listener", "commandcode", "1.0", "1.2")

    @dbus.service.signal(BUS_NAME, signature="uu")
    def NotificationClosed(self, nid, reason):
        pass

    @dbus.service.signal(BUS_NAME, signature="us")
    def ActionInvoked(self, nid, key):
        pass

    def close_id(self, nid, reason):
        found = None
        with lock:
            for n in active:
                if n["id"] == nid:
                    found = n
                    break
            if found:
                active.remove(found)
                save_active()
        if found:
            log_event("closed", {**found, "reason": reason})
            self.NotificationClosed(nid, reason)
            write_state()
            print(f"closed [{nid}]", flush=True)


def battery_loop(listener):
    warned_levels = set()
    while True:
        cap = None
        status = ""
        for b in ("BAT0", "BAT1"):
            try:
                with open(f"/sys/class/power_supply/{b}/capacity") as f:
                    cap = int(f.read().strip())
                try:
                    with open(f"/sys/class/power_supply/{b}/status") as f:
                        status = f.read().strip()
                except (OSError, ValueError):
                    pass
                break
            except (OSError, ValueError):
                continue
        if cap is not None and status != "Charging":
            for level in (30, 20, 10, 5):
                if cap <= level and level not in warned_levels:
                    warned_levels.add(level)
                    if level <= 10:
                        urgency = "CRITICAL"
                        body = "plug in NOW or shutdown is imminent"
                    elif level <= 20:
                        urgency = "low"
                        body = "battery low - plug in"
                    else:
                        urgency = "notice"
                        body = "on battery - consider plugging in"
                    with lock:
                        global next_id
                        nid = next_id
                        next_id += 1
                        n = {"id": nid, "app": "battery",
                             "summary": f"battery {cap}% ({urgency})",
                             "body": body, "actions": [],
                             "ts": datetime.now(timezone.utc).isoformat()}
                        active.append(n)
                        while len(active) > MAX_ACTIVE:
                            active.pop(0)
                        save_active()
                    log_event("notified", n)
                    play_sound()
                    write_state()
                    print(f"battery warning at {cap}% (id {nid})", flush=True)
            if cap > 35:
                warned_levels.clear()
        elif status == "Charging" and cap is not None and cap > 35:
            warned_levels.clear()
        time.sleep(30)


def main():
    load_active()
    write_state()
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    name = dbus.service.BusName(BUS_NAME, bus)
    listener = Listener(bus)
    print(f"claimed {BUS_NAME}, serving", flush=True)
    threading.Thread(target=battery_loop, args=(listener,),
                     daemon=True).start()
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
