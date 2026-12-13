import QtQuick
import Quickshell
import Quickshell.Io
import "../Palette.js" as P
import "BasePanel.qml"

// Bluetooth panel: power toggle, known devices with live connected state,
// bounded scan. bluetoothctl is always wrapped in `timeout` because a wedged
// BlueZ daemon would otherwise block forever.
BasePanel {
    id: p
    property bool open: false
    visible: open
    align: "right"
    alignX: 160
    cardWidth: 460
    cardHeight: 420

    property bool powered: false
    property var devices: []
    property string message: ""
    property bool scanning: false

    onOpenChanged: if (open) refresh()

    Timer {
        interval: 6000
        running: p.open
        repeat: true
        onTriggered: p.refresh()
    }
    Timer {
        id: afterAction
        interval: 2500
        repeat: false
        onTriggered: p.refresh()
    }
    Timer {
        id: scanDone
        interval: 11000
        repeat: false
        onTriggered: { p.scanning = false; afterAction.restart() }
    }

    Process {
        id: infoProc
        command: ["bash", "-lc",
            "echo P; timeout 2 bluetoothctl show 2>/dev/null | grep -m1 'Powered:';" +
            "echo D; timeout 2 bluetoothctl devices 2>/dev/null;" +
            "echo C; timeout 2 bluetoothctl devices Connected 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var text = String(this.text)
                var seg = text.split(/^[PDC]$/m)
                p.powered = (seg[1] || "").indexOf("yes") >= 0
                var connected = ({})
                var clines = (seg[3] || "").split("\n")
                for (var c = 0; c < clines.length; c++) {
                    var cf = clines[c].trim().split(" ")
                    if (cf[0] === "Device" && cf[1]) connected[cf[1]] = true
                }
                var out = []
                var lines = (seg[2] || "").split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var f = lines[i].trim().split(" ")
                    if (f[0] !== "Device" || !f[1]) continue
                    var name = f.slice(2).join(" ")
                    out.push({ mac: f[1], name: name !== "" ? name : f[1], connected: !!connected[f[1]] })
                }
                out.sort(function (a, b) {
                    if (a.connected !== b.connected) return a.connected ? -1 : 1
                    return a.name.localeCompare(b.name)
                })
                p.devices = out
            }
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector {
            onStreamFinished: {
                var t = String(this.text).trim()
                if (t !== "") p.message = t.split("\n").pop()
                afterAction.restart()
            }
        }
    }

    function run(cmd) {
        Quickshell.execDetached(["bash", "-lc", "sound click"])
        actionProc.command = ["bash", "-lc", "timeout 15 " + cmd + " 2>&1 | tail -3"]
        actionProc.running = true
    }
    function refresh() {
        infoProc.running = false
        infoProc.running = true
    }
    function choose(d) {
        if (d.connected) run("bluetoothctl disconnect " + d.mac)
        else run("bluetoothctl connect " + d.mac)
    }

    Rectangle {
        x: 0; y: 0; width: parent.width; height: P.barHeight
        color: "transparent"
        Text {
            x: P.pad; anchors.verticalCenter: parent.verticalCenter
            color: P.dim; font.family: P.font; font.pixelSize: 10
            text: "bluetooth"
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: P.pad
            anchors.verticalCenter: parent.verticalCenter
            color: P.dimmer; font.family: P.font; font.pixelSize: 9
            text: p.powered ? "on" : "off"
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: run("bluetoothctl power " + (p.powered ? "off" : "on"))
        }
    }
    Rectangle { x: 0; y: P.barHeight; width: parent.width; height: 1; color: P.hair }

    ListView {
        id: list
        x: 0; y: P.barHeight + 1
        width: parent.width
        height: parent.height - y - 21
        clip: true
        model: p.devices
        delegate: Rectangle {
            required property var modelData
            width: list.width; height: P.rowHeight
            color: m.containsMouse ? P.wash : "transparent"
            Rectangle {
                width: 2; height: parent.height
                color: modelData.connected ? P.accent : "transparent"
            }
            Text {
                x: P.pad; width: parent.width - 150
                anchors.verticalCenter: parent.verticalCenter
                color: modelData.connected ? P.hover : P.text
                font.family: P.font; font.pixelSize: 11
                elide: Text.ElideRight
                text: modelData.name
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: P.pad
                anchors.verticalCenter: parent.verticalCenter
                color: P.dimmer; font.family: P.font; font.pixelSize: 9
                text: modelData.connected ? "connected" : modelData.mac
            }
            MouseArea {
                id: m
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: p.choose(modelData)
            }
        }
    }

    // Scanning row doubles as a device-count line.
    Text {
        visible: p.devices.length === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: P.barHeight + 70
        color: P.dimmer; font.family: P.font; font.pixelSize: 10
        text: p.powered ? "no known devices" : "bluetooth is off"
    }

    Rectangle { x: 0; y: parent.height - 21; width: parent.width; height: 1; color: P.hair }
    Text {
        x: P.pad; y: parent.height - 15
        width: parent.width - 2 * P.pad
        elide: Text.ElideRight
        color: P.dimmer; font.family: P.font; font.pixelSize: 9
        text: p.message !== "" ? p.message
            : p.scanning ? "scanning 10s"
            : "click connects · header toggles"
    }
    Text {
        anchors.right: parent.right; anchors.rightMargin: P.pad
        y: parent.height - 15
        color: p.scanning ? P.dimmer : P.text
        font.family: P.font; font.pixelSize: 9
        text: "scan"
        MouseArea {
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (p.scanning) return
                p.scanning = true
                p.message = ""
                Quickshell.execDetached(["bash", "-lc", "sound click"])
                Quickshell.execDetached(["bash", "-lc", "timeout 10 bluetoothctl --timeout 8 scan on >/dev/null 2>&1"])
                scanDone.restart()
            }
        }
    }
}
