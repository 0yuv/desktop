import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Palette.js" as P

// A panel that drops from the top bar or rises from the bottom bar. Every menu
// in the shell is one of these; they differ only in content.
PanelWindow {
    id: win

    // "top" hangs below the top bar, "bottom" rises above the bottom bar.
    property string edge: "top"
    property int cardWidth: 460
    property int cardHeight: 380
    // Set by the owner: content declared inside a panel lands in the card.
    default property alias contentData: card.data

    // Emitted when the panel wants to close (escape, action taken, click).
    signal dismiss()

    anchors.top: win.edge === "top"
    anchors.bottom: win.edge === "bottom"
    anchors.left: true

    margins.left: Math.max(0, Math.round((screen.width - win.cardWidth) / 2))
    margins.top: win.edge === "top" ? 30 : 0
    margins.bottom: win.edge === "bottom" ? 30 : 0

    implicitWidth: win.cardWidth
    implicitHeight: win.cardHeight
    color: "transparent"
    exclusiveZone: 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
        id: card
        width: win.cardWidth
        height: win.cardHeight
        color: P.panel
        border.width: 1
        border.color: P.border
        radius: 0
        focus: true

        Keys.onEscapePressed: win.dismiss()
    }

}
