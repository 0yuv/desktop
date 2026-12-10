import QtQuick
import Quickshell
import Quickshell.Io
import "../Palette.js" as P
import "ActionPanel.qml"

// Voice controls for the yore stack. Replaces `yore-voice menu` (wofi).
ActionPanel {
    id: p
    title: "voice"
    align: "left"
    alignX: 426
    cardWidth: 420
    note: p.statusLine

    property string statusText: ""

    // First line of the status, short enough for the title row.
    readonly property string statusLine: {
        var line = statusText.split("\n")[0].trim()
        return line.length > 38 ? line.substring(0, 38) + "…" : line
    }

    Process {
        id: statusProc
        command: ["yore-voice", "status"]
        stdout: StdioCollector {
            onStreamFinished: p.statusText = this.text.trim()
        }
    }

    function act(cmd) { Quickshell.execDetached(cmd) }

    function refresh() { statusProc.running = true }

    onOpenChanged: if (open) { statusProc.running = true; p.build() }

    function build() {
        p.actions = [
            { label: "toggle alerts", sub: "silence or resume speech", run: function () { p.act(["yore-voice", "toggle"]) } },
            { label: "summarize latest", sub: "", run: function () { p.act(["yore-voice", "summarize"]) } },
            { label: "dismiss latest", sub: "", run: function () { p.act(["yore-voice", "dismiss"]) } },
            { label: "open the TUI", sub: "yore tui", run: function () { p.act(["foot", "-e", "yore", "tui"]) } },
            { label: "refresh status", sub: "", run: function () { statusProc.running = true } }
        ]
    }
}
