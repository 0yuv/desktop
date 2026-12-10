import QtQuick
import Quickshell
import Quickshell.Io
import "../Palette.js" as P
import "ActionPanel.qml"

// Clipboard history: pick an entry and put it back on the clipboard. Replaces
// clip.sh's wofi menu.
ActionPanel {
    id: p
    title: "clipboard"
    cardWidth: 520
    cardHeight: 360

    property var entries: []

    Process {
        id: readProc
        command: ["bash", "-c", "tac \"$HOME/.local/state/hypr/clip-history\" 2>/dev/null | head -40"]
        stdout: StdioCollector {
            onStreamFinished: {
                p.entries = this.text.split("\n").filter(function (l) { return l.trim() !== "" })
                p.build()
            }
        }
    }

    function copyBack(text) {
        // Base64 keeps arbitrary clipboard text safe through a shell.
        var b64 = Qt.btoa(unescape(encodeURIComponent(text)))
        Quickshell.execDetached(["bash", "-c",
            "printf '%s' '" + b64 + "' | base64 -d | wl-copy; hyprctl notify 1 1200 \"cccccc\" \"Copied back to clipboard\" 2>/dev/null"])
        p.dismiss()
    }

    function refresh() { readProc.running = true }

    function build() {
        var out = []
        for (var i = 0; i < p.entries.length; i++) {
            var e = p.entries[i]
            out.push({
                label: e,
                sub: "copy",
                run: (function (text) { return function () { p.copyBack(text) } })(e)
            })
        }
        if (out.length === 0) out.push({ label: "clipboard history is empty", sub: "", run: function () {} })
        p.actions = out
    }
}
