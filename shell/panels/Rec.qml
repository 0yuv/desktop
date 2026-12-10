import QtQuick
import Quickshell
import "../Palette.js" as P
import "ActionPanel.qml"

// Recording controls. Replaces rec.sh's wofi menu.
ActionPanel {
    id: p
    title: "record"
    align: "left"
    alignX: 595
    cardWidth: 380

    function rec(args) { Quickshell.execDetached(["rec"].concat(args)) }

    actions: [
        { label: "start fullscreen", sub: "", run: function () { p.rec(["start", "fullscreen", "none"]) } },
        { label: "start fullscreen + mic", sub: "", run: function () { p.rec(["start", "fullscreen", "mic"]) } },
        { label: "start fullscreen + system", sub: "desktop audio", run: function () { p.rec(["start", "fullscreen", "system"]) } },
        { label: "start region", sub: "pick an area", run: function () { p.rec(["start", "region", "none"]) } },
        { label: "stop", sub: "", run: function () { p.rec(["stop"]) } },
        { label: "open recordings folder", sub: "", run: function () { Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/Videos"]) } }
    ]
}
