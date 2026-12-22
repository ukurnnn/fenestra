pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "menuparts" as MenuParts

BarPopupWindow {
    id: root
    WlrLayershell.namespace: "quickshell-powermenu"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? panel : null; radius: panel.radius }
    }

    IpcHandler { target: "powermenu"; function toggle(): void { root.togglePanel() } }

    readonly property var actions: [
        { icon: "󰌾", label: I18n.t("Заблокировать", "Lock"), cmd: ["qs", "ipc", "call", "lock", "lock"], dangerous: false },
        { icon: "󰍃", label: I18n.t("Выйти", "Sign out"), cmd: CompositorService.logoutCommand, dangerous: true },
        { icon: "󰒲", label: I18n.t("Сон", "Sleep"), cmd: ["systemctl", "suspend"], dangerous: true },
        { icon: "󰜉", label: I18n.t("Перезагрузка", "Restart"), cmd: ["systemctl", "reboot"], dangerous: true },
        { icon: "󰐥", label: I18n.t("Выключение", "Shut down"), cmd: ["systemctl", "poweroff"], dangerous: true }
    ]
    property int holdDuration: 900

    function runAction(cmd) {
        if (!root.visible || root.closing || !cmd || !cmd.length) return
        Quickshell.execDetached(cmd)
        root.dismiss()
    }
    CloseHandler { target: root }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.18)
        opacity: root.revealProgress
        MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }

    BarPopupSurface {
        id: panel
        host: root
        preferredWidth: 380
        preferredHeight: body.implicitHeight + 2 * Theme.popupInset

        MouseArea { anchors.fill: parent }

        Flickable {
            id: scroll
            function showItem(item) {
                if (!item.activeFocus) return
                const y = item.mapToItem(body, 0, 0).y
                contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height),
                    Math.min(y, Math.max(contentY, y + item.height - height))))
            }
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            clip: true
            contentWidth: width
            contentHeight: body.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: body
                width: parent.width
                spacing: 12
                Keys.onEscapePressed: event => { root.dismiss(); event.accepted = true }

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "󰐥"; color: Theme.accent; font.family: FontConfig.family; font.pixelSize: Math.round((20) * FontConfig.scale)}
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text { text: I18n.t("Питание", "Power"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale); font.bold: true }
                        Text { text: PowerProfileService.available ? (PowerProfileService.labelFor(PowerProfileService.current) + " • " + PowerProfileService.backendLabel()) : I18n.t("Профили недоступны", "Profiles unavailable"); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    MenuParts.PopupAction {
                        id: closeButton
                        text: "×"
                        accessibleLabel: I18n.t("Закрыть", "Close")
                        font.pixelSize: Math.round(19 * FontConfig.scale)
                        hoverInk: Theme.red
                        onClicked: root.dismiss()
                        onActiveFocusChanged: scroll.showItem(this)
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
                            Layout.preferredHeight: Math.round(48 * Theme.popupWidthScale)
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
                                return idx
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
                                border.color: Theme.chipFillHover; border.width: 1
                            }

                            Rectangle {
                                id: sliderThumb
                                visible: profileSlider.currentIndex >= 0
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
                                        enabled: !PowerProfileService.busy
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.RadioButton
                                        Accessible.name: PowerProfileService.labelFor(modelData)
                                        Accessible.checkable: true
                                        Accessible.checked: active
                                        Accessible.onPressAction: choose()
                                        function choose() { if (enabled && root.visible && !root.closing) PowerProfileService.setProfile(modelData) }
                                        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) choose(); event.accepted = true }
                                        Keys.onEnterPressed: event => { if (!event.isAutoRepeat) choose(); event.accepted = true }
                                        Keys.onSpacePressed: event => { if (!event.isAutoRepeat) choose(); event.accepted = true }
                                        onActiveFocusChanged: scroll.showItem(this)
                                        Rectangle {
                                            anchors.fill: parent; anchors.margins: 1
                                            color: "transparent"; radius: 11
                                            border.width: profileOption.activeFocus ? Theme.focusWidth : 0
                                            border.color: profileOption.active ? Theme.accentInk : Theme.fg
                                        }
                                        Column {
                                            anchors.centerIn: parent
                                            width: Math.max(1, parent.width - 6)
                                            spacing: 1
                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: PowerProfileService.iconFor(profileOption.modelData); color: profileOption.active ? Theme.accentInk : Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: PowerProfileService.labelFor(profileOption.modelData); color: profileOption.active ? Theme.accentInk : Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)}
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: profileOption.choose()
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


                // Power actions at bottom
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 2
                    Text { text: I18n.t("Действия", "Actions"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale); font.bold: true }
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Для действий, кроме блокировки, удерживайте кнопку или пробел.",
                                    "Hold the button or Space for session and power actions.")
                        color: Theme.fgMuted; wrapMode: Text.Wrap
                        font.family: FontConfig.family; font.pixelSize: Math.round(10 * FontConfig.scale)
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: tiles.tileRows * tiles.tileH + Math.max(0, tiles.tileRows - 1) * 10

                    GridLayout {
                        id: tiles
                        anchors.top: parent.top
                        width: parent.width
                        readonly property int tileW: Math.round(100 * Theme.popupWidthScale)
                        readonly property int tileH: Math.round(76 * Theme.popupWidthScale)
                        readonly property int gap: 10
                        readonly property int cols: Math.max(1, Math.min(rep.count, Math.floor((width + gap) / (tileW + gap))))
                        readonly property int tileRows: Math.ceil(rep.count / cols)
                        columns: cols
                        columnSpacing: gap
                        rowSpacing: gap

                        Repeater {
                            id: rep
                            model: root.actions
                            delegate: Rectangle {
                                id: powerTile
                                required property var modelData
                                enabled: modelData.cmd.length > 0
                                opacity: enabled ? 1 : 0.5
                                Layout.fillWidth: true
                                Layout.preferredHeight: tiles.tileH
                                radius: Theme.tileRadius
                                color: holdArea.containsMouse ? Theme.emphasis(false, false, holdArea.containsMouse) : Theme.chipFill
                                property bool keyHeld: false
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.label
                                Accessible.description: modelData.dangerous ? I18n.t("Удерживайте пробел для подтверждения", "Hold Space to confirm") : ""
                                Accessible.onPressAction: {
                                    if (!enabled || !root.visible || root.closing) return
                                    if (modelData.dangerous) forceActiveFocus(Qt.TabFocusReason)
                                    else root.runAction(modelData.cmd)
                                }
                                onActiveFocusChanged: {
                                    if (activeFocus) scroll.showItem(this)
                                    else { keyHeld = false; holdArea.cancelHold() }
                                }
                                onEnabledChanged: if (!enabled && holdArea) { keyHeld = false; holdArea.cancelHold() }
                                Keys.onPressed: event => {
                                    if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) return
                                    event.accepted = true
                                    if (event.isAutoRepeat || keyHeld || holdArea.pressed || root.closing) return
                                    keyHeld = true
                                    holdArea.beginHold()
                                }
                                Keys.onReleased: event => {
                                    if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) return
                                    event.accepted = true
                                    if (event.isAutoRepeat || !keyHeld) return
                                    keyHeld = false
                                    holdArea.releaseHold(activeFocus)
                                }
                                border.color: activeFocus ? Theme.controlFocusInk(color, Theme.fg) : Theme.chipFillHover
                                border.width: activeFocus ? Theme.focusWidth : 1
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
                                        color: holdArea.containsMouse ? Theme.tileInk(false, true, false, powerTile.color) : (powerTile.modelData.dangerous ? Theme.red : Theme.accent)
                                        font.family: FontConfig.family; font.pixelSize: Math.round((22) * FontConfig.scale)}
                                    Text {
                                        width: parent.width
                                        text: powerTile.modelData.dangerous && holdTimer.running ? Math.round(holdArea.holdProgress * 100) + "%" : powerTile.modelData.label
                                        color: Theme.tileInk(false, holdArea.containsMouse, true, powerTile.color)
                                        font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    id: holdArea
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    property real holdProgress: 0
                                    property bool fired: false
                                    function beginHold() {
                                        fired = false; holdProgress = 0
                                        if (powerTile.modelData.dangerous) { holdFill.restart(); holdTimer.restart() }
                                    }
                                    function cancelHold() { holdTimer.stop(); holdFill.stop(); holdProgress = 0 }
                                    function releaseHold(accept) {
                                        cancelHold()
                                        if (accept && !powerTile.modelData.dangerous && !root.closing && root.visible && !fired) {
                                            fired = true; root.runAction(powerTile.modelData.cmd)
                                        }
                                    }
                                    onPressed: { powerTile.keyHeld = false; powerTile.forceActiveFocus(Qt.MouseFocusReason); beginHold() }
                                    onReleased: releaseHold(containsMouse)
                                    onExited: if (!powerTile.keyHeld) cancelHold()
                                    onCanceled: cancelHold()
                                    NumberAnimation {
                                        id: holdFill
                                        target: holdArea; property: "holdProgress"
                                        from: 0; to: 1; duration: root.holdDuration
                                    }
                                    // A single monotonic Qt timeout authorizes the operation.
                                    // Neither a wall-clock jump nor animation completion can trigger it.
                                    Timer {
                                        id: holdTimer; interval: root.holdDuration
                                        onTriggered: {
                                            const holding = powerTile.keyHeld ? powerTile.activeFocus
                                                              : holdArea.pressed && holdArea.containsMouse
                                            if (!root.visible || root.closing || !powerTile.enabled || !holding || holdArea.fired) {
                                                holdArea.cancelHold(); return
                                            }
                                            holdArea.fired = true
                                            holdArea.cancelHold()
                                            root.runAction(powerTile.modelData.cmd)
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
