import QtQuick
import Quickshell
import "../Palette.js" as P
import "BasePanel.qml"

// A list of actions. Every menu that used to be a wofi text list is one of these.
BasePanel {
    id: p
    property bool open: false
    visible: open
    // [{ label, sub, run }]
    property var actions: []
    property int rowHeight: 36

    Rectangle {
        x: 20; y: 14; width: parent.width - 40; height: 22
        color: "transparent"
        Text {
            anchors.fill: parent
            color: P.dim; font.family: "monospace"; font.pixelSize: 12
            text: p.title
        }
        Text {
            anchors.fill: parent
            horizontalAlignment: Text.AlignRight
            visible: p.note !== ""
            color: P.dimmer; font.family: "monospace"; font.pixelSize: 12
            elide: Text.ElideRight
            text: p.note
        }
    }
    Rectangle { x: 20; y: 42; width: parent.width - 40; height: 1; color: P.border }

    property string title: ""
    property string note: ""

    ListView {
        id: list
        x: 8; y: 52; width: parent.width - 16; height: parent.height - 60
        clip: true
        model: p.actions
        currentIndex: p.actions.length > 0 ? 0 : -1
        Keys.onDownPressed: if (list.currentIndex < p.actions.length - 1) list.currentIndex++
        Keys.onUpPressed: if (list.currentIndex > 0) list.currentIndex--
        Keys.onReturnPressed: p.trigger(list.currentIndex)
        Keys.onEscapePressed: p.dismiss()
        focus: true

        delegate: Rectangle {
            required property var modelData
            required property int index
            width: list.width
            height: p.rowHeight
            color: index === list.currentIndex ? "rgba(255,255,255,0.07)" : "transparent"
            Rectangle {
                visible: index === list.currentIndex
                width: 2; height: parent.height; color: P.accent
            }
            Text {
                x: 12; width: parent.width - 140
                anchors.verticalCenter: parent.verticalCenter
                color: index === list.currentIndex ? P.hover : P.fg
                font.family: "monospace"; font.pixelSize: 14
                elide: Text.ElideRight
                text: modelData.label
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: (modelData.sub || "") !== ""
                color: P.dimmer; font.family: "monospace"; font.pixelSize: 12
                elide: Text.ElideLeft
                text: modelData.sub || ""
            }
            MouseArea {
                anchors.fill: parent
                onClicked: { list.currentIndex = index; p.trigger(index) }
            }
        }
    }

    function trigger(i) {
        if (i < 0 || i >= p.actions.length) return
        var a = p.actions[i]
        p.dismiss()
        if (a.run) a.run()
    }

    // Owner sets `open`; when it flips true, call refresh() if present.
    onOpenChanged: if (open && p.refresh) p.refresh()
}
