import QtQuick
import Quickshell
import Quickshell.Io
import "../Palette.js" as P
import "BasePanel.qml"

// Wi-Fi panel: radio toggle, live network list, in-panel password prompt.
// Every external call is bounded so nmcli can never hang the shell.
BasePanel {
    id: p
    property bool open: false
    visible: open
    align: "right"
    alignX: 236
    cardWidth: 480
    cardHeight: 440

    property var networks: []
    property bool radioOn: false
    property string iface: "wlan0"
    property string connectedSsid: ""
    property string wiredName: ""
    property string pendingSsid: ""
    property string message: ""

    onOpenChanged: if (open) refresh()

    Timer {
        interval: 5000
        running: p.open && p.pendingSsid === ""
        repeat: true
        onTriggered: p.refresh()
    }
    Timer {
        id: afterAction
        interval: 1800
        repeat: false
        onTriggered: p.refresh()
    }

    Process {
        id: infoProc
        command: ["bash", "-lc",
            "timeout 3 nmcli radio wifi 2>/dev/null; echo '--'; " +
            "timeout 3 nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = String(this.text).split("--")
                p.radioOn = (parts[0] || "").trim() === "enabled"
                var lines = (parts[1] || "").split("\n")
                p.iface = ""
                p.wiredName = ""
                for (var i = 0; i < lines.length; i++) {
                    var f = lines[i].trim().split(":")
                    if (f.length > 1 && f[1] === "wifi") p.iface = f[0]
                    if (f.length > 3 && f[1] === "ethernet" && f[2] === "connected") p.wiredName = f[3]
                }
            }
        }
    }

    Process {
        id: listProc
        command: ["bash", "-lc", "timeout 4 nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var out = []
                var seen = ({})
                var lines = String(this.text).split("\n")
                for (var i = 0; i < lines.length; i++) {
                    var line = lines[i]
                    if (line.trim() === "") continue
                    var parts = line.split(":")
                    var inUse = parts.shift()
                    var security = parts.pop()
                    var signal = parts.pop()
                    var ssid = parts.join(":")
                    if (ssid === "") continue
                    var sig = parseInt(signal, 10) || 0
                    if (seen[ssid] && seen[ssid].signal >= sig) continue
                    seen[ssid] = {
                        ssid: ssid,
                        signal: sig,
                        secure: security !== "" && security !== "--",
                        active: inUse === "*"
                    }
                    out.push(seen[ssid])
                }
                var list = Object.keys(seen).map(function (k) { return seen[k] })
                list.sort(function (a, b) {
                    if (a.active !== b.active) return a.active ? -1 : 1
                    return b.signal - a.signal
                })
                p.networks = list
                var active = list.filter(function (n) { return n.active })[0]
                p.connectedSsid = active ? active.ssid : ""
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
        actionProc.command = ["bash", "-lc", "timeout 20 " + cmd + " 2>&1"]
        actionProc.running = true
    }

    function refresh() {
        infoProc.running = false
        listProc.running = false
        infoProc.running = true
        listProc.running = true
    }

    function choose(n) {
        if (n.active) {
            run("nmcli device disconnect " + p.iface)
            return
        }
        if (n.secure) {
            p.pendingSsid = n.ssid
            p.password = ""
            p.message = ""
            password.forceActiveFocus()
        } else {
            connectTo(n.ssid, "")
        }
    }

    function connectTo(ssid, password) {
        var s = String(ssid).replace(/'/g, "'\\''")
        var cmd = "nmcli device wifi connect '" + s + "'"
        if (password !== "") cmd += " password '" + String(password).replace(/'/g, "'\\''") + "'"
        p.pendingSsid = ""
        p.message = "connecting to " + ssid
        run(cmd)
    }

    // Header: same height as a bar module.
    Rectangle {
        x: 0; y: 0; width: parent.width; height: P.barHeight
        color: "transparent"
        Text {
            x: P.pad; anchors.verticalCenter: parent.verticalCenter
            color: P.dim; font.family: P.font; font.pixelSize: 10
            text: "network"
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: P.pad
            anchors.verticalCenter: parent.verticalCenter
            color: p.radioOn ? P.text : P.dimmer
            font.family: P.font; font.pixelSize: 10
            text: p.connectedSsid !== "" ? p.connectedSsid
                : p.wiredName !== "" ? "wired · " + p.wiredName
                : p.radioOn ? "not connected" : "wifi off"
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (p.radioOn) run("nmcli radio wifi off")
                else run("nmcli radio wifi on")
            }
        }
    }
    Rectangle { x: 0; y: P.barHeight; width: parent.width; height: 1; color: P.hair }

    // Password prompt, shown in place of the first list row.
    Rectangle {
        visible: p.pendingSsid !== ""
        x: 0; y: P.barHeight + 1; width: parent.width; height: P.rowHeight
        color: P.wash
        Rectangle { width: 2; height: parent.height; color: P.accent }
        TextInput {
            id: password
            x: P.pad; width: parent.width - 2 * P.pad; height: parent.height
            verticalAlignment: TextInput.AlignVCenter
            echoMode: TextInput.Password
            color: P.fg
            selectionColor: P.dimmer
            selectedTextColor: P.fg
            font.family: P.font; font.pixelSize: 11
            focus: p.pendingSsid !== ""
            onAccepted: p.connectTo(p.pendingSsid, password.text)
            Keys.onEscapePressed: { p.pendingSsid = ""; p.message = "" }
            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: password.text === ""
                color: P.dimmer
                font.family: P.font; font.pixelSize: 11
                text: "password for " + p.pendingSsid
            }
        }
    }

    ListView {
        id: list
        x: 0; y: P.barHeight + 1 + (p.pendingSsid !== "" ? P.rowHeight : 0)
        width: parent.width
        height: parent.height - y - 21
        clip: true
        model: p.networks
        delegate: Rectangle {
            required property var modelData
            width: list.width; height: P.rowHeight
            color: m.containsMouse ? P.wash : "transparent"
            Rectangle {
                width: 2; height: parent.height
                color: modelData.active ? P.accent : "transparent"
            }
            Text {
                x: P.pad; width: parent.width - 150
                anchors.verticalCenter: parent.verticalCenter
                color: modelData.active ? P.hover : P.text
                font.family: P.font; font.pixelSize: 11
                elide: Text.ElideRight
                text: modelData.ssid
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: P.pad
                anchors.verticalCenter: parent.verticalCenter
                color: P.dimmer; font.family: P.font; font.pixelSize: 9
                text: (modelData.active ? "connected · " : "") +
                      (modelData.secure ? "secured · " : "") + modelData.signal + "%"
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

    Text {
        visible: p.networks.length === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: P.barHeight + 70
        color: P.dimmer; font.family: P.font; font.pixelSize: 10
        text: p.iface === "" ? "no wifi hardware detected" : "no networks in range"
    }

    Rectangle { x: 0; y: parent.height - 21; width: parent.width; height: 1; color: P.hair }
    Text {
        x: P.pad; y: parent.height - 15
        width: parent.width - 2 * P.pad
        elide: Text.ElideRight
        color: P.dimmer; font.family: P.font; font.pixelSize: 9
        text: p.message !== "" ? p.message
            : p.pendingSsid !== "" ? "enter connect · esc cancel"
            : "click to connect · header toggles wifi · esc close"
    }
}
