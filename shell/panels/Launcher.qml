import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "../Palette.js" as P
import "BasePanel.qml"

// The launcher: type to filter, arrows to move, Enter to open. Three sources:
// installed applications (default), open windows (mode "windows"), and PATH
// commands (mode "cmd"). Styled as a bar segment: 28 px rows, hairline rules,
// 11 px monospace.
BasePanel {
    id: p
    property bool open: false
    property string mode: "apps"
    visible: open
    cardWidth: 520
    cardHeight: 420
    align: "left"
    alignX: 40

    // Item list, rebuilt when the query or mode changes.
    property var items: []

    // PATH commands, loaded once on first use.
    property var commands: []
    Process {
        id: cmdProc
        command: ["bash", "-c", "compgen -c | grep -E '^[A-Za-z0-9][A-Za-z0-9._+-]*$' | sort -u"]
        stdout: StdioCollector {
            onStreamFinished: {
                p.commands = this.text.split("\n").filter(function (l) { return l !== "" })
                if (p.open && p.mode === "cmd") p.rebuild()
            }
        }
    }
    function ensureCommands() {
        if (p.commands.length === 0 && !cmdProc.running) cmdProc.running = true
    }

    function rebuild() {
        var q = search.text.toLowerCase().trim()
        var out = []
        if (p.mode === "windows") {
            for (var i = 0; i < Hyprland.toplevels.values.length; i++) {
                var t = Hyprland.toplevels.values[i]
                var title = String(t.title || "")
                if (q !== "" && title.toLowerCase().indexOf(q) < 0) continue
                out.push({ label: title, sub: t.activated ? "focused" : "", toplevel: t })
            }
        } else if (p.mode === "cmd") {
            p.ensureCommands()
            var words = p.commands
            for (var k = 0; k < words.length; k++) {
                var w = words[k]
                if (q !== "" && w.toLowerCase().indexOf(q) < 0) continue
                out.push({ label: w, sub: "run", cmd: w })
            }
        } else {
            var apps = DesktopEntries.applications.values
            for (var j = 0; j < apps.length; j++) {
                var a = apps[j]
                if (!a || a.noDisplay) continue
                var name = String(a.name || "")
                if (q !== "" && name.toLowerCase().indexOf(q) < 0) continue
                out.push({ label: name, sub: String(a.genericName || ""), entry: a })
            }
            out.sort(function (x, y) { return x.label.localeCompare(y.label) })
        }
        p.items = out
        list.currentIndex = out.length > 0 ? 0 : -1
    }

    function launch(item) {
        if (!item) return
        Quickshell.execDetached(["bash", "-lc", "sound return"])
        if (item.toplevel) { item.toplevel.activate(); p.dismiss() }
        else if (item.entry) { item.entry.execute(); p.dismiss() }
        else if (item.cmd) {
            Quickshell.execDetached(["bash", "-lc", item.cmd])
            p.dismiss()
        }
    }

    onOpenChanged: if (open) {
        search.text = ""
        search.forceActiveFocus()
        if (p.mode === "cmd") p.ensureCommands()
        p.rebuild()
    }
    onModeChanged: if (open) p.rebuild()

    // Desktop entries load asynchronously; rebuild when they arrive.
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { if (p.open && p.mode !== "windows") p.rebuild() }
    }

    // Search row, same height as a bar module.
    TextInput {
        id: search
        x: P.pad; y: 0; width: parent.width - 2 * P.pad; height: P.barHeight
        verticalAlignment: TextInput.AlignVCenter
        color: P.fg
        selectionColor: P.dimmer
        selectedTextColor: P.fg
        font.family: P.font
        font.pixelSize: 12
        cursorVisible: true
        onTextChanged: p.rebuild()
        Keys.onDownPressed: { if (list.currentIndex < p.items.length - 1) list.currentIndex++ }
        Keys.onUpPressed: { if (list.currentIndex > 0) list.currentIndex-- }
        Keys.onReturnPressed: p.launch(p.items[list.currentIndex])
        Keys.onEscapePressed: p.dismiss()

        Text {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            visible: search.text === ""
            color: P.dimmer
            font.family: P.font
            font.pixelSize: 12
            text: p.mode === "windows" ? "switch window" : p.mode === "cmd" ? "run command" : "open"
        }
    }

    Rectangle { x: 0; y: P.barHeight; width: parent.width; height: 1; color: P.hair }

    ListView {
        id: list
        x: 0; y: P.barHeight + 1
        width: parent.width
        height: parent.height - P.barHeight - 1 - 21
        clip: true
        model: p.items
        currentIndex: -1
        delegate: Rectangle {
            required property var modelData
            required property int index
            width: list.width
            height: 28
            color: index === list.currentIndex ? P.wash : "transparent"
            Rectangle {
                visible: index === list.currentIndex
                width: 2; height: parent.height; color: P.accent
            }
            Text {
                x: P.pad; width: parent.width - 130
                anchors.verticalCenter: parent.verticalCenter
                color: index === list.currentIndex ? P.hover : P.text
                font.family: P.font; font.pixelSize: 11
                elide: Text.ElideRight
                text: modelData.label
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: P.pad
                anchors.verticalCenter: parent.verticalCenter
                visible: (modelData.sub || "") !== ""
                color: P.dimmer; font.family: P.font; font.pixelSize: 9
                elide: Text.ElideLeft
                text: modelData.sub
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onEntered: list.currentIndex = index
                onClicked: { list.currentIndex = index; p.launch(modelData) }
            }
        }
    }

    // Footer: hints, quiet.
    Rectangle { x: 0; y: parent.height - 21; width: parent.width; height: 1; color: P.hair }
    Text {
        x: P.pad; y: parent.height - 15
        color: P.dimmer; font.family: P.font; font.pixelSize: 9
        text: (p.mode === "windows" ? "enter switch" : p.mode === "cmd" ? "enter run" : "enter open") + " · esc close"
    }
}
