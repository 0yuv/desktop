import QtQuick
import Quickshell
import "../Palette.js" as P
import "ActionPanel.qml"

// Power and session menu. Replaces power-menu.sh (wofi text list).
ActionPanel {
    id: p
    title: "power"
    align: "left"
    alignX: 9
    cardWidth: 340

    actions: [
        { label: "lock", sub: "hyprlock", run: function () { Quickshell.execDetached(["hyprlock"]) } },
        { label: "logout", sub: "end the session", run: function () { Quickshell.execDetached(["hyprctl", "dispatch", "exit"]) } },
        { label: "suspend", sub: "", run: function () { Quickshell.execDetached(["systemctl", "suspend"]) } },
        { label: "reboot", sub: "", run: function () { Quickshell.execDetached(["systemctl", "reboot"]) } },
        { label: "shutdown", sub: "", run: function () { Quickshell.execDetached(["systemctl", "poweroff"]) } }
    ]
}
