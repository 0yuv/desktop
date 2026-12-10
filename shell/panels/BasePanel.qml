import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Palette.js" as P

// A section panel that extends the bar: it sits flush against the bar edge,
// uses the same background, hairline rules, and monospace scale, and anchors
// beside the module that opened it (left column, right column, or centered).
PanelWindow {
    id: win

    // "top" hangs from the top bar, "bottom" rises from the bottom bar.
    property string edge: "top"
    // "left", "right", or "center", measured from the screen edge.
    property string align: "center"
    property int alignX: P.pad
    property int cardWidth: 460
    property int cardHeight: 380
    // Set by the owner: content declared inside a panel lands in the card.
    default property alias contentData: card.data

    // Emitted when the panel wants to close (escape, action taken, click).
    signal dismiss()

    anchors.top: win.edge === "top"
    anchors.bottom: win.edge === "bottom"
    anchors.left: win.align !== "right"
    anchors.right: win.align === "right"

    margins.left: win.align === "center"
        ? Math.max(0, Math.round((screen.width - win.cardWidth) / 2))
        : (win.align === "left" ? win.alignX : 0)
    margins.right: win.align === "right" ? win.alignX : 0
    margins.top: win.edge === "top" ? P.barHeight : 0
    margins.bottom: win.edge === "bottom" ? P.barHeight : 0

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
        radius: 0
        focus: true

        // Hairline frame: sides plus the edge opposite the bar, so the panel
        // reads as a continuation of the bar instead of a floating dialog.
        Rectangle { x: 0; y: 0; width: 1; height: parent.height; color: P.border }
        Rectangle { x: parent.width - 1; y: 0; width: 1; height: parent.height; color: P.border }
        Rectangle {
            x: 0; width: parent.width; height: 1; color: P.border
            y: win.edge === "top" ? parent.height - 1 : 0
        }

        Keys.onEscapePressed: win.dismiss()
    }
}
