pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

Item {
    id: root
    implicitWidth: trayRow.implicitWidth
    implicitHeight: vertical ? trayRow.implicitHeight : 24

    property var panelWindow: null
    property bool vertical: false

    Grid {
        id: trayRow
        anchors.centerIn: parent
        columns: root.vertical ? 2 : Math.max(1, trays.count)
        rowSpacing: 4
        columnSpacing: 8

        Repeater {
            id: trays
            model: SystemTray.items

            delegate: Item {
                id: trayItem
                required property var modelData
                width: 20
                height: 20

                Image {
                    id: trayIcon
                    anchors.fill: parent
                    source: trayItem.modelData.icon
                    sourceSize.width: 20
                    sourceSize.height: 20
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
                    anchor.gravity: BarConfig.effectivePosition === "right" ? Edges.Top | Edges.Left : BarConfig.effectivePosition === "bottom" ? Edges.Top | Edges.Right : Edges.Bottom | Edges.Right
                    anchor.rect.x: BarConfig.effectivePosition === "left" ? root.panelWindow.width : BarConfig.effectivePosition === "right" ? 0 : globalPos.x
                    anchor.rect.y: BarConfig.vertical ? globalPos.y : BarConfig.effectivePosition === "bottom" ? 0 : globalPos.y + trayIcon.height
                    anchor.rect.width: trayIcon.width
                    anchor.rect.height: trayIcon.height
                }
            }
        }
    }
}
