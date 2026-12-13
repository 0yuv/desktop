import QtQuick
import Quickshell
import Quickshell.Io
import "../Palette.js" as P
import "ActionPanel.qml"

// Voice controls for the yore stack.
ActionPanel {
    id: p
    title: "voice"
    align: "left"
    alignX: 426
    cardWidth: 420
    note: p.statusLine

    property string statusText: ""
    // Live STT partials, written by ai-mic while the mic is recording.
    property string liveText: ""
    readonly property bool live: liveText !== ""

    // Title row, action rows, then the live line when there is one. The extra
    // height is the text area only; every other row keeps its geometry.
    maxRows: 5
    cardHeight: P.barHeight + 21
        + Math.min(Math.max(p.actions.length, 1), p.maxRows) * P.rowHeight
        + (p.live ? 44 : 0)

    // First line of the status, short enough for the title row.
    readonly property string statusLine: {
        var line = statusText.split("\n")[0].trim()
        return line.length > 38 ? line.substring(0, 38) + "…" : line
    }

    // The newest words matter, so show the tail of the partial transcript.
    readonly property string liveTail: {
        var t = liveText
        if (t.length > 120) {
            t = t.substring(t.length - 120)
            var cut = t.indexOf(" ")
            if (cut > 0 && cut < 20) t = t.substring(cut + 1)
            t = "…" + t
        }
        return t
    }

    Process {
        id: statusProc
        command: ["yore-voice", "status"]
        stdout: StdioCollector {
            onStreamFinished: p.statusText = this.text.trim()
        }
    }

    // Two tiny reads, at most twice a second, only while the panel is open.
    Process {
        id: liveProc
        command: ["sh", "-c", 'cat "$HOME/.cache/ai-mic-live.txt" 2>/dev/null']
        stdout: StdioCollector {
            onStreamFinished: p.liveText = this.text.trim()
        }
    }

    Timer {
        id: liveTick
        interval: 500
        repeat: true
        running: p.open
        onTriggered: if (!liveProc.running) liveProc.running = true
    }

    Text {
        visible: p.live
        x: P.pad
        width: parent.width - 2 * P.pad
        height: 32
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        text: p.liveTail
        color: P.text
        font.family: P.font
        font.pixelSize: 10
        lineHeight: 1.1
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        clip: true
        verticalAlignment: Text.AlignTop
    }

    function act(cmd) { Quickshell.execDetached(cmd) }

    function refresh() { statusProc.running = true; liveProc.running = true }

    onOpenChanged: if (open) { statusProc.running = true; p.build() } else { p.liveText = "" }

    function build() {
        p.actions = [
            { label: "toggle alerts", sub: "silence or resume speech", run: function () { p.act(["yore-voice", "toggle"]) } },
            { label: "summarize latest", sub: "", run: function () { p.act(["yore-voice", "summarize"]) } },
            { label: "dismiss latest", sub: "", run: function () { p.act(["yore-voice", "dismiss"]) } },
            { label: "open the TUI", sub: "yore tui", run: function () { p.act(["foot", "-e", "yore", "tui"]) } },
            { label: "refresh status", sub: "", run: function () { statusProc.running = true; liveProc.running = true } }
        ]
    }
}
