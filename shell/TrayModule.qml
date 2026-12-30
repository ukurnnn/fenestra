pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

Item {
    id: root
    implicitWidth: trayRow.implicitWidth
    implicitHeight: vertical ? (trays.count > 0 ? trayRow.implicitHeight : 0) : 24

    property var panelWindow: null
    property bool vertical: false
    readonly property string edge: panelWindow?.effectivePosition ?? BarConfig.effectivePosition
    property real availableWidth: 0
    readonly property real uiScale: FontConfig.scale
    readonly property real verticalCell: Math.round(22 * uiScale)
    readonly property real verticalGap: Math.round(3 * uiScale)

    Grid {
        id: trayRow
        anchors.centerIn: parent
        columns: root.vertical ? (trays.count > 1 && (root.availableWidth <= 0
                    || 2 * root.verticalCell + root.verticalGap <= root.availableWidth) ? 2 : 1)
            : Math.max(1, trays.count)
        rowSpacing: root.vertical ? root.verticalGap : 4
        columnSpacing: root.vertical ? root.verticalGap : 8

        Repeater {
            id: trays
            model: SystemTray.items

            delegate: Item {
                id: trayItem
                required property var modelData
                width: root.vertical ? root.verticalCell : 20
                height: width
                Rectangle {
                    anchors.fill: parent
                    visible: root.vertical
                    color: mouseArea.containsMouse ? Theme.chipFillHover : "transparent"
                    radius: Math.round(6 * root.uiScale)
                }

                Image {
                    id: trayIcon
                    anchors.centerIn: parent
                    width: root.vertical ? Math.round(17 * root.uiScale) : 20
                    height: width
                    source: trayItem.modelData.icon
                    sourceSize.width: width
                    sourceSize.height: height
                    smooth: true
                }

                MouseArea {
                    id: mouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                    onClicked: (mouse) => {
                        if (mouse.button === Qt.RightButton) {
                            if (trayItem.modelData.hasMenu && root.panelWindow) {
                                menuAnchor.open()
                            }
                        } else if (mouse.button === Qt.LeftButton) {
                            trayItem.modelData.activate()
                        }
                    }
                }

                QsMenuAnchor {
                    id: menuAnchor
                    menu: trayItem.modelData.menu
                    anchor.window: root.panelWindow

                    // Вычисляем абсолютную позицию иконки внутри PanelWindow
                    property point globalPos: root.panelWindow
                        ? trayIcon.mapToItem(root.panelWindow.contentItem, 0, 0)
                        : Qt.point(0, 0)

                    anchor.edges: Edges.Top | Edges.Left
                    anchor.gravity: root.edge === "right" ? Edges.Top | Edges.Left : root.edge === "bottom" ? Edges.Top | Edges.Right : Edges.Bottom | Edges.Right
                    anchor.rect.x: root.edge === "left" ? root.panelWindow.width : root.edge === "right" ? 0 : globalPos.x
                    anchor.rect.y: root.vertical ? globalPos.y : root.edge === "bottom" ? 0 : globalPos.y + trayIcon.height
                    anchor.rect.width: trayIcon.width
                    anchor.rect.height: trayIcon.height
                }
            }
        }
    }
}
