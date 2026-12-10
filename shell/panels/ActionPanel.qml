import QtQuick
import Quickshell
import "../Palette.js" as P
import "BasePanel.qml"

// A list of actions in the bar's language: 28 px rows, 11 px monospace, the
// same hairline rules and 2 px accent as the bar, padding matching a module.
BasePanel {
    id: p
    property bool open: false
    visible: open
    // [{ label, sub, run }]
    property var actions: []
    property int rowHeight: P.rowHeight
    property int maxRows: 10
    property string title: ""
    property string note: ""
    property string hint: "enter run · esc close"

    // Height follows the content and caps at maxRows, so small menus are small.
    cardHeight: P.barHeight + 21 + Math.min(Math.max(p.actions.length, 1), p.maxRows) * rowHeight

    // Title row, the same height as a bar module.
    Rectangle {
        x: 0; y: 0; width: parent.width; height: P.barHeight
        color: "transparent"
        Text {
            x: P.pad; anchors.verticalCenter: parent.verticalCenter
            color: P.dim; font.family: P.font; font.pixelSize: 10
            text: p.title
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: P.pad
            anchors.verticalCenter: parent.verticalCenter
            visible: p.note !== ""
            width: parent.width - 130
            horizontalAlignment: Text.AlignRight
            color: P.dimmer; font.family: P.font; font.pixelSize: 9
            elide: Text.ElideLeft
            text: p.note
        }
    }
    Rectangle { x: 0; y: P.barHeight; width: parent.width; height: 1; color: P.hair }

    ListView {
        id: list
        x: 0; y: P.barHeight + 1
        width: parent.width
        height: parent.height - P.barHeight - 1 - 21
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
                text: modelData.sub || ""
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onEntered: list.currentIndex = index
                onClicked: { list.currentIndex = index; p.trigger(index) }
            }
        }
    }

    // Footer: hints, quiet, same hairline as a module divider.
    Rectangle { x: 0; y: parent.height - 21; width: parent.width; height: 1; color: P.hair }
    Text {
        x: P.pad; y: parent.height - 15
        color: P.dimmer; font.family: P.font; font.pixelSize: 9
        text: p.hint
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
