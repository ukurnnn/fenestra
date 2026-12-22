pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: root
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    visible: false
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-powermenu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? panel : null; radius: panel.radius }
    }

    IpcHandler { target: "powermenu"; function toggle(): void { root.visible = !root.visible } }

    readonly property var actions: [
        { icon: "󰌾", label: I18n.t("Заблокировать", "Lock"), cmd: ["qs", "ipc", "call", "lock", "lock"], dangerous: false },
        { icon: "󰍃", label: I18n.t("Выйти", "Sign out"), cmd: CompositorService.logoutCommand, dangerous: true },
        { icon: "󰒲", label: I18n.t("Сон", "Sleep"), cmd: ["systemctl", "suspend"], dangerous: true },
        { icon: "󰜉", label: I18n.t("Перезагрузка", "Restart"), cmd: ["systemctl", "reboot"], dangerous: true },
        { icon: "󰐥", label: I18n.t("Выключение", "Shut down"), cmd: ["systemctl", "poweroff"], dangerous: true }
    ]
    property int holdDuration: 900

    function runAction(cmd) {
        if (!cmd || !cmd.length) return
        Quickshell.execDetached(cmd)
        root.visible = false
    }
    CloseHandler { target: root }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.18)
        opacity: root.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }
        MouseArea { anchors.fill: parent; onClicked: root.visible = false }
    }

    GlassSurface {
        id: panel
        anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
        anchors.rightMargin: root.visible ? 10 : -width - 24
        anchors.topMargin: 10; anchors.bottomMargin: 10
        width: 340
        radius: 20
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        opacity: root.visible ? 1 : 0

        Behavior on anchors.rightMargin { NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14

            // Header
            RowLayout {
                Layout.fillWidth: true
                Text { text: "󰐥"; color: Theme.accent; font.family: FontConfig.family; font.pixelSize: Math.round((20) * FontConfig.scale)}
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 0
                    Text { text: I18n.t("Питание", "Power"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale); font.bold: true }
                    Text { text: PowerProfileService.available ? (PowerProfileService.labelFor(PowerProfileService.current) + " • " + PowerProfileService.backendLabel()) : I18n.t("Профили недоступны", "Profiles unavailable"); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight; Layout.fillWidth: true }
                }
                Rectangle {
                    implicitWidth: 28; implicitHeight: 28; radius: 8
                    color: closeArea.containsMouse ? Theme.chipFillHover : "transparent"
                    Text { anchors.centerIn: parent; text: "󰅖"; color: closeArea.containsMouse ? Theme.red : Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                    MouseArea { id: closeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.visible = false }
                }
            }

            // Power profile slider
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: profileCol.implicitHeight + 20
                radius: 14
                color: Theme.glassPanelSoft
                border.color: Theme.glassBorder; border.width: 1

                ColumnLayout {
                    id: profileCol
                    anchors.fill: parent; anchors.margins: 10; spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: I18n.t("Профиль питания", "Power profile"); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); font.bold: true }
                        Item { Layout.fillWidth: true }
                        Text {
                            visible: PowerProfileService.busy
                            text: "…"
                            color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                    }

                    // Segmented slider
                    Item {
                        id: profileSlider
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44
                        visible: PowerProfileService.available
                        opacity: PowerProfileService.busy ? 0.7 : 1

                        property var profiles: {
                            var p = PowerProfileService.profiles || []
                            var order = ["power-saver", "balanced", "performance"]
                            var out = []
                            for (let i = 0; i < order.length; i++) if (p.indexOf(order[i]) !== -1) out.push(order[i])
                            return out.length > 0 ? out : p
                        }
                        property int count: Math.max(1, profiles.length)
                        property int currentIndex: {
                            var idx = profiles.indexOf(PowerProfileService.current)
                            return idx >= 0 ? idx : 0
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
                            border.color: Theme.chipFillHover; border.width: 1
                        }

                        Rectangle {
                            id: sliderThumb
                            property real segW: profileSlider.width / profileSlider.count
                            x: profileSlider.currentIndex * segW + 3
                            y: 3
                            width: segW - 6
                            height: parent.height - 6
                            radius: 10
                            color: Theme.accentButton(false)
                            Behavior on x { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
                            Behavior on width { NumberAnimation { duration: Theme.motionFeedback } }
                        }

                        Row {
                            anchors.fill: parent
                            Repeater {
                                model: profileSlider.profiles
                                delegate: Item {
                                    id: profileOption
                                    required property var modelData
                                    required property int index
                                    width: profileSlider.width / profileSlider.count
                                    height: profileSlider.height

                                    property bool active: profileSlider.currentIndex === index
                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 1
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: PowerProfileService.iconFor(profileOption.modelData); color: profileOption.active ? Theme.accentInk : Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: PowerProfileService.labelFor(profileOption.modelData); color: profileOption.active ? Theme.accentInk : Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)}
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: PowerProfileService.setProfile(profileOption.modelData)
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: !PowerProfileService.available
                        text: PowerProfileService.statusMessage || I18n.t("Недоступно", "Unavailable")
                        color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); wrapMode: Text.WordWrap
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: PowerProfileService.available && PowerProfileService.backend === "governor"
                        text: I18n.t("Переключение может запросить pkexec", "Switching may require pkexec")
                        color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale); wrapMode: Text.WordWrap
                    }
                }
            }

            Item { Layout.fillHeight: true }

            // Power actions at bottom
            Text { text: I18n.t("Действия", "Actions"); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); font.bold: true }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: tiles.tileRows * tiles.tileH + Math.max(0, tiles.tileRows - 1) * 10

                GridLayout {
                    id: tiles
                    anchors.top: parent.top
                    width: parent.width
                    readonly property int tileW: 88
                    readonly property int tileH: 84
                    readonly property int gap: 10
                    readonly property int cols: Math.max(1, Math.min(rep.count, Math.floor((width + gap) / (tileW + gap))))
                    readonly property int tileRows: Math.ceil(rep.count / cols)
                    columns: cols
                    columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                    rowSpacing: gap

                    Repeater {
                        id: rep
                        model: root.actions
                        delegate: Rectangle {
                            id: powerTile
                            required property var modelData
                            enabled: modelData.cmd.length > 0
                            opacity: enabled ? 1 : 0.5
                            width: 88; height: 84; radius: 14
                            color: holdArea.containsMouse ? Theme.emphasis(false, false, holdArea.containsMouse) : Theme.chipFill
                            border.color: Theme.chipFillHover
                            border.width: 1
                            clip: true
                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                            Rectangle {
                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                width: parent.width * holdArea.holdProgress
                                radius: parent.radius
                                visible: powerTile.modelData.dangerous
                                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.32)
                            }

                            Column {
                                anchors.centerIn: parent
                                width: parent.width - 12
                                spacing: 6
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: powerTile.modelData.icon
                                    color: holdArea.containsMouse ? Theme.accentInk : (powerTile.modelData.dangerous ? Theme.red : Theme.accent)
                                    font.family: FontConfig.family; font.pixelSize: Math.round((22) * FontConfig.scale)}
                                Text {
                                    width: parent.width
                                    text: holdArea.pressed ? Math.round(holdArea.holdProgress * 100) + "%" : powerTile.modelData.label
                                    color: holdArea.containsMouse ? Theme.accentInk : Theme.fgMuted
                                    font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }

                            MouseArea {
                                id: holdArea
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                property real holdProgress: 0
                                property bool fired: false
                                onPressed: { fired = false; holdProgress = 0; if (powerTile.modelData.dangerous) holdTimer.restart() }
                                onReleased: {
                                    if (powerTile.modelData.dangerous) { holdTimer.stop(); holdProgress = 0; return }
                                    if (!fired) { fired = true; root.runAction(powerTile.modelData.cmd) }
                                }
                                onCanceled: { holdTimer.stop(); holdProgress = 0; fired = false }
                                Timer {
                                    id: holdTimer; interval: 16; repeat: true
                                    onTriggered: {
                                        if (!holdArea.pressed) { stop(); holdArea.holdProgress = 0; return }
                                        holdArea.holdProgress = Math.min(1, holdArea.holdProgress + (16 / root.holdDuration))
                                        if (holdArea.holdProgress >= 1 && !holdArea.fired) {
                                            holdArea.fired = true; stop(); root.runAction(powerTile.modelData.cmd); holdArea.holdProgress = 0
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
}
