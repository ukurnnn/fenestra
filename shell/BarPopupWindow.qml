pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

PopupWindow {
    id: popup
    required property var panelWindow
    property Item anchorItem: null
    property real anchorCenterX: -1
    required property real naturalWidth
    required property real naturalHeight
    readonly property string side: BarConfig.effectivePosition
    readonly property real availableWidth: (panelWindow?.screen?.width ?? 1280)
        - (BarConfig.vertical ? BarConfig.panelThickness : 0) - 16
    readonly property real availableHeight: (panelWindow?.screen?.height ?? 720)
        - (BarConfig.vertical ? 0 : BarConfig.panelThickness) - 16
    readonly property point buttonOrigin: visible && anchorItem && panelWindow
        ? anchorItem.mapToItem(panelWindow.contentItem, 0, 0) : Qt.point(0, 0)
    readonly property real centerX: anchorCenterX >= 0 ? anchorCenterX
        : anchorItem ? buttonOrigin.x + anchorItem.width / 2 : (panelWindow?.width ?? 0) / 2
    readonly property real revealProgress: reveal.progress
    readonly property int pivot: side === "left" ? Item.Left : side === "right" ? Item.Right
        : side === "bottom" ? Item.Bottom : Item.Top

    anchor.window: panelWindow
    anchor.gravity: side === "right" ? Edges.Bottom | Edges.Left
        : side === "bottom" ? Edges.Top | Edges.Right : Edges.Bottom | Edges.Right
    anchor.rect.x: side === "left" ? (panelWindow?.width ?? 0) : side === "right" ? 0
        : Math.max(8, Math.min((panelWindow?.width ?? 0) - width - 8, centerX - width / 2))
    anchor.rect.y: BarConfig.vertical ? Math.max(0, Math.min((panelWindow?.height ?? 0) - height, buttonOrigin.y))
        : side === "bottom" ? 0 : (panelWindow?.height ?? 48)
    anchor.rect.width: 1
    anchor.rect.height: 1
    implicitWidth: Math.max(1, Math.min(availableWidth, naturalWidth * Theme.popupWidthScale))
    implicitHeight: Math.max(1, Math.min(availableHeight, naturalHeight))
    visible: false
    color: "transparent"
    grabFocus: true
    PopupReveal { id: reveal; shown: popup.visible }
}
