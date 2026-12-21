import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: root
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    visible: false
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-thememenu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? menuBox : null; radius: menuBox.radius }
    }

    property int focusIndex: 0

    IpcHandler {
        target: "thememenu"
        function toggle(): void { root.visible = !root.visible }
    }

    onVisibleChanged: {
        if (visible) {
            root.focusIndex = Theme.current === "mocha" ? 0 : 1
            keyHandler.forceActiveFocus()
        }
    }

    Item {
        id: keyHandler
        anchors.fill: parent
        focus: true

        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                root.focusIndex = 0
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                root.focusIndex = 1
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                Theme.setTheme(root.focusIndex === 0 ? "mocha" : "latte")
                root.visible = false
                event.accepted = true
            } else if (event.key === Qt.Key_Escape) {
                root.visible = false
                event.accepted = true
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.visible = false
    }

    GlassSurface {
        id: menuBox
        anchors.centerIn: parent

        width: 360
        height: 200
        radius: 16
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        animateColor: true

        opacity: root.visible ? 1 : 0
        scale: Theme.reducedMotion ? 1 : (root.visible ? 1.0 : 0.94)

        Behavior on opacity { NumberAnimation { duration: Theme.motionFade } }
        Behavior on scale { NumberAnimation { duration: Theme.motionDuration(220); easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "󰔎"
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((18) * FontConfig.scale)}

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Тема оформления", "Theme")
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((16) * FontConfig.scale)
                    font.bold: true
                }

                Text {
                    text: "󰅖"
                    color: closeArea.containsMouse ? Theme.red : Theme.overlay
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((16) * FontConfig.scale)
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.visible = false
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.chipFill
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: tiles.tileRows * tiles.tileH + Math.max(0, tiles.tileRows - 1) * 10

                GridLayout {
                    id: tiles
                    anchors.top: parent.top
                    width: parent.width
                    readonly property int tileW: 120
                    readonly property int tileH: 96
                    readonly property int gap: 10
                    // Mocha + Latte
                    readonly property int cols: Math.max(1, Math.min(2, Math.floor((width + gap) / (tileW + gap))))
                    readonly property int tileRows: Math.ceil(2 / cols)
                    columns: cols
                    columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                    rowSpacing: gap

                    // Fixed-size tiles: width/height are intentional (see computed columns above).
                    // qmllint disable Quick.layout-positioning
                    Rectangle {
                        width: 120; height: 96; radius: 16
                        color: (mochaMa.containsMouse || root.focusIndex === 0 || Theme.current === "mocha") ? Theme.emphasis(true, false, false) : Theme.chipFill
                        border.color: Theme.chipFillHover
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 16
                            spacing: 8
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰖙"
                                color: (mochaMa.containsMouse || root.focusIndex === 0 || Theme.current === "mocha") ? Theme.accentInk : Theme.fg
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((28) * FontConfig.scale)}
                            Text {
                                width: parent.width
                                text: "Mocha"
                                color: (mochaMa.containsMouse || root.focusIndex === 0 || Theme.current === "mocha") ? Theme.accentInk : Theme.fgMuted
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((12) * FontConfig.scale)
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }

                        MouseArea {
                            id: mochaMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Theme.setTheme("mocha")
                                root.visible = false
                            }
                        }
                    }

                    // qmllint disable Quick.layout-positioning
                    Rectangle {
                        width: 120; height: 96; radius: 16
                        color: (latteMa.containsMouse || root.focusIndex === 1 || Theme.current === "latte") ? Theme.emphasis(true, false, false) : Theme.chipFill
                        border.color: Theme.chipFillHover
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 16
                            spacing: 8
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "󰖚"
                                color: (latteMa.containsMouse || root.focusIndex === 1 || Theme.current === "latte") ? Theme.accentInk : Theme.fg
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((28) * FontConfig.scale)}
                            Text {
                                width: parent.width
                                text: "Latte"
                                color: (latteMa.containsMouse || root.focusIndex === 1 || Theme.current === "latte") ? Theme.accentInk : Theme.fgMuted
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((12) * FontConfig.scale)
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }

                        MouseArea {
                            id: latteMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Theme.setTheme("latte")
                                root.visible = false
                            }
                        }
                    }
                    // qmllint enable Quick.layout-positioning
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("← → выбрать · Enter применить · Esc закрыть", "← → select · Enter apply · Esc close")
                color: Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round((10) * FontConfig.scale)}
        }
    }
}
