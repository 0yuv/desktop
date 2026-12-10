import QtQuick
import Quickshell
import Quickshell.Io
import "../Palette.js" as P
import "ActionPanel.qml"

// Notification list: dismiss one, clear all, toggle do-not-disturb. Replaces
// notif-menu.sh. Dismissal goes through DBus CloseNotification so the listener
// queue empties too.
ActionPanel {
    id: p
    title: "notifications"
    align: "left"
    alignX: 971
    cardWidth: 460

    property var notifs: []

    Process {
        id: readProc
        command: ["cat", Quickshell.env("HOME") + "/.cache/notifs.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { p.notifs = JSON.parse(this.text) } catch (e) { p.notifs = [] }
                p.build()
            }
        }
    }

    function closeId(id) {
        Quickshell.execDetached(["busctl", "--user", "call", "org.freedesktop.Notifications",
            "/org/freedesktop/Notifications", "org.freedesktop.Notifications",
            "CloseNotification", "u", String(id)])
    }

    function clearAll() {
        for (var i = 0; i < p.notifs.length; i++) closeId(p.notifs[i].id)
        Quickshell.execDetached(["bash", "-c",
            "sleep 0.3; printf '[]' > \"$HOME/.cache/notifs.json\"; \"$HOME/bin/notif-refresh-state\"; hyprctl dismissnotify 2>/dev/null"])
        p.dismiss()
    }

    function dismissOne(id) {
        closeId(id)
        Quickshell.execDetached(["bash", "-c",
            "sleep 0.2; python3 -c \"import json,os;p=os.path.expanduser('~/.cache/notifs.json');ns=[n for n in json.load(open(p)) if n['id']!=" + id +
            "];json.dump(ns,open(p,'w'))\"; \"$HOME/bin/notif-refresh-state\""])
        p.dismiss()
    }

    function refresh() { readProc.running = true }

    function build() {
        var out = []
        for (var i = 0; i < p.notifs.length; i++) {
            var n = p.notifs[i]
            out.push({
                label: (n.app ? n.app + ": " : "") + (n.summary || ""),
                sub: "dismiss",
                run: (function (id) { return function () { p.dismissOne(id) } })(n.id)
            })
        }
        out.push({ label: "clear all", sub: p.notifs.length + " notification(s)", run: function () { p.clearAll() } })
        out.push({ label: "toggle do-not-disturb", sub: "", run: function () {
            Quickshell.execDetached(["bash", "-c",
                "f=\"$HOME/.cache/notif-dnd\"; if [ -f \"$f\" ]; then rm -f \"$f\"; else touch \"$f\"; fi; \"$HOME/bin/notif-refresh-state\""])
            p.dismiss()
        } })
        p.actions = out
    }
}
