import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pagePower
    property var cc: null
                            anchors.fill: parent
                            opacity: cc.currentPage === "power" ? 1 : 0
                            visible: opacity > 0
                            transform: Translate { x: cc.currentPage === "power" ? 0 : 12 }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
                            clip: true
                            contentWidth: width
                            contentHeight: powerCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: powerCol
                                width: parent.width
                                spacing: 10

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    color: Theme.surface
                                    visible: PowerProfileService.available
                                    implicitHeight: ppCol.implicitHeight + 20

                                    Column {
                                        id: ppCol
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 10

                                        RowLayout {
                                            width: parent.width
                                            spacing: 8
                                            Text { text: "󰾅"; color: Theme.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                                            Text { Layout.fillWidth: true; text: "Профиль питания"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true }
                                            Text { text: PowerProfileService.labelFor(PowerProfileService.current); color: Theme.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: true }
                                        }

                                        Item {
                                            id: ccProfileSlider
                                            width: parent.width
                                            height: 44
                                            property var profiles: {
                                                var p = PowerProfileService.profiles || []
                                                var order = ["power-saver", "balanced", "performance"]
                                                var out = []
                                                for (var i = 0; i < order.length; i++) if (p.indexOf(order[i]) !== -1) out.push(order[i])
                                                return out.length > 0 ? out : p
                                            }
                                            property int count: Math.max(1, profiles.length)
                                            property int currentIndex: { var idx = profiles.indexOf(PowerProfileService.current); return idx >= 0 ? idx : 0 }

                                            Rectangle { anchors.fill: parent; radius: 12; color: Theme.bg; border.color: Theme.surface1; border.width: 1 }
                                            Rectangle {
                                                property real segW: ccProfileSlider.width / ccProfileSlider.count
                                                x: ccProfileSlider.currentIndex * segW + 3; y: 3; width: segW - 6; height: parent.height - 6
                                                radius: 10; color: Theme.accent
                                                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                                            }
                                            Row {
                                                anchors.fill: parent
                                                Repeater {
                                                    model: ccProfileSlider.profiles
                                                    delegate: Item {
                                                        required property var modelData
                                                        required property int index
                                                        width: ccProfileSlider.width / ccProfileSlider.count
                                                        height: ccProfileSlider.height
                                                        property bool active: ccProfileSlider.currentIndex === index
                                                        Column {
                                                            anchors.centerIn: parent; spacing: 1
                                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: PowerProfileService.iconFor(modelData); color: active ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: PowerProfileService.labelFor(modelData); color: active ? Theme.bg : Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9 }
                                                        }
                                                        MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: PowerProfileService.setProfile(modelData) }
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: PowerProfileService.statusMessage
                                            color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Item {
                                    width: parent.width
                                    readonly property int rows: Math.ceil(5 / tiles.cols)
                                    height: rows * 80 + Math.max(0, rows - 1) * 10

                                    GridLayout {
                                        id: tiles
                                        anchors.top: parent.top
                                        width: parent.width
                                        readonly property int minTileW: 96
                                        readonly property int tileH: 80
                                        readonly property int gap: 10
                                        readonly property int cols: Math.max(1, Math.min(5, Math.floor((width + gap) / (minTileW + gap))))
                                        readonly property real tileW: (width - (cols - 1) * gap) / cols
                                        columns: cols
                                        columnSpacing: gap
                                        rowSpacing: gap

                                        Repeater {
                                            model: [
                                                { icon: "󰌾", label: "Заблокировать", cmd: ["loginctl", "lock-session"], danger: false },
                                                { icon: "󰍃", label: "Выйти из сессии", cmd: ["niri", "msg", "action", "quit", "-s"], danger: true },
                                                { icon: "󰒲", label: "Сон", cmd: ["systemctl", "suspend"], danger: true },
                                                { icon: "󰜉", label: "Перезагрузка", cmd: ["systemctl", "reboot"], danger: true },
                                                { icon: "󰐥", label: "Выключение", cmd: ["systemctl", "poweroff"], danger: true }
                                            ]
                                            delegate: Rectangle {
                                                required property var modelData
                                                required property int index
                                                width: tiles.tileW
                                                height: tiles.tileH
                                                radius: 14
                                                color: pHoldArea.containsMouse ? Theme.surface1 : Theme.surface
                                                border.color: (cc.navZone === "content" && cc.currentPage === "power" && cc.contentFocusIndex === index) ? Theme.accent : (modelData.danger ? Qt.rgba(Theme.orange.r, Theme.orange.g, Theme.orange.b, 0.35) : Theme.surface1)
                                                border.width: (cc.navZone === "content" && cc.currentPage === "power" && cc.contentFocusIndex === index) ? 2 : 1
                                                Behavior on color { ColorAnimation { duration: 140 } }
                                                clip: true

                                                Rectangle {
                                                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                                    width: parent.width * pHoldArea.holdProgress
                                                    radius: 14
                                                    color: Qt.rgba(Theme.orange.r, Theme.orange.g, Theme.orange.b, 0.32)
                                                    visible: modelData.danger
                                                }

                                                Column {
                                                    visible: tiles.tileW < 150
                                                    anchors.centerIn: parent
                                                    spacing: 4
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: modelData.icon
                                                        color: modelData.danger ? Theme.red : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
                                                    }
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        width: 84
                                                        horizontalAlignment: Text.AlignHCenter
                                                        text: modelData.label
                                                        color: Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        visible: modelData.danger
                                                        text: pHoldArea.pressed ? Math.round(pHoldArea.holdProgress * 100) + "%" : "Удержать"
                                                        color: pHoldArea.pressed ? Theme.yellow : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                                    }
                                                }

                                                Row {
                                                    visible: tiles.tileW >= 150
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 12
                                                    anchors.rightMargin: 12
                                                    spacing: 8
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 24
                                                        text: modelData.icon
                                                        color: modelData.danger ? Theme.red : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 24
                                                    }
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width - 72
                                                        text: modelData.label
                                                        color: Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                    }
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 40
                                                        horizontalAlignment: Text.AlignRight
                                                        visible: modelData.danger
                                                        text: pHoldArea.pressed ? Math.round(pHoldArea.holdProgress * 100) + "%" : "Удержать"
                                                        color: pHoldArea.pressed ? Theme.yellow : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                MouseArea {
                                                    id: pHoldArea
                                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    property real holdProgress: 0
                                                    property bool fired: false
                                                    property int holdMs: 900

                                                    onPressed: { fired = false; holdProgress = 0; if (modelData.danger) pHoldTimer.restart() }
                                                    onReleased: {
                                                        if (modelData.danger) { pHoldTimer.stop(); holdProgress = 0; return }
                                                        if (!fired) { fired = true; cc.visible = false; Quickshell.execDetached(modelData.cmd) }
                                                    }
                                                    onCanceled: { pHoldTimer.stop(); holdProgress = 0; fired = false }

                                                    Timer {
                                                        id: pHoldTimer
                                                        interval: 16; repeat: true
                                                        onTriggered: {
                                                            if (!pHoldArea.pressed) { stop(); pHoldArea.holdProgress = 0; return }
                                                            pHoldArea.holdProgress = Math.min(1, pHoldArea.holdProgress + (16 / pHoldArea.holdMs))
                                                            if (pHoldArea.holdProgress >= 1 && !pHoldArea.fired) {
                                                                pHoldArea.fired = true; stop(); cc.visible = false; Quickshell.execDetached(modelData.cmd); pHoldArea.holdProgress = 0
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
