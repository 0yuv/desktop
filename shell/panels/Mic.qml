import QtQuick
import Quickshell
import Quickshell.Io
import "../Palette.js" as P
import "ActionPanel.qml"

// Microphone modes. Replaces ai-mic-menu.sh: switch mode, enable or disable a
// mode, toggle always-on, kill the mic.
ActionPanel {
    id: p
    title: "microphone"
    align: "left"
    alignX: 514
    cardWidth: 420

    property var modes: ({})

    Process {
        id: readProc
        command: ["cat", Quickshell.env("HOME") + "/.config/ai-mic/modes.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { p.modes = JSON.parse(this.text) } catch (e) { p.modes = {} }
                p.build()
            }
        }
    }

    function run(args) { Quickshell.execDetached(["ai-mic"].concat(args)) }

    function refresh() { readProc.running = true }

    function build() {
        var out = []
        for (var m in p.modes) {
            var v = p.modes[m]
            out.push({
                label: (v.enabled ? "disable " : "enable ") + m,
                sub: v.label || "",
                run: (function (mode, on) { return function () { p.run([on ? "disable" : "enable", mode]) } })(m, !!v.enabled)
            })
            out.push({
                label: "use " + m,
                sub: "switch to this mode",
                run: (function (mode) { return function () { p.run(["mode", mode]) } })(m)
            })
        }
        out.push({ label: "toggle always-on", sub: "", run: function () { p.run(["always-on", "toggle"]) } })
        out.push({ label: "kill microphone", sub: "", run: function () { p.run(["kill"]) } })
        p.actions = out
    }
}
