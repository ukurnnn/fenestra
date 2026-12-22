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
        { kind: "lock", label: I18n.t("Заблокировать", "Lock screen"), detail: I18n.t("Оставить приложения открытыми", "Leave apps running"), cmd: ["qs", "ipc", "call", "lock", "lock"], dangerous: false },
        { kind: "logout", label: I18n.t("Выйти", "Sign out"), detail: I18n.t("Завершить сеанс", "End this session"), cmd: CompositorService.logoutCommand, dangerous: true },
        { kind: "sleep", label: I18n.t("Сон", "Sleep"), detail: I18n.t("Сохранить сеанс в памяти", "Keep session in memory"), cmd: ["systemctl", "suspend"], dangerous: true },
        { kind: "restart", label: I18n.t("Перезагрузка", "Restart"), detail: I18n.t("Загрузить систему заново", "Reboot the system"), cmd: ["systemctl", "reboot"], dangerous: true },
        { kind: "off", label: I18n.t("Выключение", "Shut down"), detail: I18n.t("Отключить питание", "Power off the computer"), cmd: ["systemctl", "poweroff"], dangerous: true }
    ]
    property int holdDuration: 900
    readonly property color profileFill: Qt.tint(Theme.bg, Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, Theme.materialLight ? .11 : .15))
    function profileHint() {
        switch (PowerProfileService.current) {
        case "power-saver": return I18n.t("Меньше расход энергии и нагрев.", "Uses less energy and produces less heat.")
        case "balanced": return I18n.t("Баланс скорости и расхода энергии.", "Balances speed and energy use.")
        case "performance": return I18n.t("Скорость важнее экономии энергии.", "Prioritizes speed over energy savings.")
        default: return ""
        }
    }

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
        preferredWidth: 448
        readingSurface: true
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

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true; text: I18n.t("Питание и сеанс", "Power & session")
                        color: Theme.fg; font.family: FontConfig.family
                        font.pixelSize: Math.round(21 * FontConfig.scale); font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                    MenuParts.PopupAction {
                        id: closeButton
                        text: "×"; accessibleLabel: I18n.t("Закрыть", "Close")
                        font.pixelSize: Math.round(19 * FontConfig.scale); hoverInk: Theme.red
                        onClicked: root.dismiss()
                        onActiveFocusChanged: scroll.showItem(this)
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: profileCol.implicitHeight + 24
                    radius: Theme.tileRadius; color: root.profileFill
                    ColumnLayout {
                        id: profileCol
                        anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 5
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true; text: I18n.t("Профиль питания", "Power profile")
                                color: Theme.readableInk(Theme.fgMuted, root.profileFill); font.family: FontConfig.family
                                font.pixelSize: Math.round(11 * FontConfig.scale); font.weight: Font.Medium
                            }
                            Text {
                                visible: PowerProfileService.available
                                text: PowerProfileService.busy ? I18n.t("Смена профиля…", "Switching…") : PowerProfileService.backendLabel()
                                color: Theme.readableInk(Theme.fgMuted, root.profileFill); font.family: FontConfig.family
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 3
                                Text {
                                    Layout.fillWidth: true; wrapMode: Text.Wrap
                                    text: PowerProfileService.available && PowerProfileService.current
                                          ? PowerProfileService.labelFor(PowerProfileService.current)
                                          : I18n.t("Профиль не определён", "No active profile")
                                    color: Theme.readableInk(Theme.fg, root.profileFill); font.family: FontConfig.family
                                    font.pixelSize: Math.round(20 * FontConfig.scale); font.weight: Font.DemiBold
                                }
                                Text {
                                    Layout.fillWidth: true; wrapMode: Text.Wrap
                                    visible: PowerProfileService.available && !!text; text: root.profileHint()
                                    color: Theme.readableInk(Theme.fgMuted, root.profileFill); font.family: FontConfig.family
                                    font.pixelSize: Math.round(11 * FontConfig.scale)
                                }
                            }
                            Rectangle {
                                visible: PowerProfileService.available && ["power-saver", "balanced", "performance"].includes(PowerProfileService.current)
                                Layout.preferredWidth: Math.round(41 * Theme.popupWidthScale); Layout.preferredHeight: Layout.preferredWidth
                                radius: Math.round(width * .32); color: Theme.paletteAccent
                                MenuParts.SessionGlyph {
                                    anchors.centerIn: parent; width: parent.width * .58; height: width
                                    kind: PowerProfileService.current; ink: Theme.readableInk(Theme.bg, Theme.paletteAccent)
                                }
                                Accessible.ignored: true
                            }
                        }

                        // Segmented slider
                        Item {
                            id: profileSlider
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            Layout.preferredHeight: Math.round(40 * FontConfig.scale)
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
                                    id: profileOptions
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
                                        Text {
                                            anchors.fill: parent; anchors.margins: 4
                                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                            text: profileOption.width >= 106 * FontConfig.scale ? PowerProfileService.labelFor(profileOption.modelData)
                                                : profileOption.modelData === "power-saver" ? I18n.t("Эко", "Saver")
                                                : profileOption.modelData === "balanced" ? I18n.t("Баланс", "Balanced")
                                                : profileOption.modelData === "performance" ? I18n.t("Макс.", "Max.") : PowerProfileService.labelFor(profileOption.modelData)
                                            color: profileOption.active ? Theme.readableInk(Theme.accentInk, sliderThumb.color) : Theme.fg
                                            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                                            font.weight: profileOption.active ? Font.DemiBold : Font.Normal
                                            elide: Text.ElideRight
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
                            text: PowerProfileService.statusMessage || I18n.t("Сменить профиль нельзя, но действия с сеансом доступны.", "Profile controls are unavailable. Session actions still work.")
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
                    Text { text: I18n.t("Действия с сеансом", "Session actions"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale); font.bold: true }
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Для подтверждения удерживайте кнопку или пробел 0,9 с. Блокировка срабатывает сразу.",
                                    "Hold a button or Space for 0.9 s to confirm. Lock screen is immediate.")
                        color: Theme.fgMuted; wrapMode: Text.Wrap
                        font.family: FontConfig.family; font.pixelSize: Math.round(10 * FontConfig.scale)
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: tiles.implicitHeight

                    GridLayout {
                        id: tiles
                        anchors.top: parent.top
                        width: parent.width
                        readonly property int gap: 7
                        readonly property int cols: width >= 374 * Theme.popupWidthScale ? 2 : 1
                        columns: cols; columnSpacing: gap; rowSpacing: gap
                        Repeater {
                            id: rep
                            model: root.actions
                            delegate: Rectangle {
                                id: powerTile
                                required property var modelData
                                enabled: modelData.cmd.length > 0
                                opacity: enabled ? 1 : 0.5
                                Layout.fillWidth: true; Layout.preferredWidth: 1
                                Layout.columnSpan: modelData.kind === "lock" ? tiles.cols : 1
                                Layout.preferredHeight: Math.max(Math.round(53 * FontConfig.scale), tileBody.implicitHeight + 18)
                                radius: Theme.tileRadius
                                readonly property color actionInk: modelData.kind === "off" ? Theme.red : modelData.kind === "lock" ? Theme.accent : Theme.fgMuted
                                color: holdArea.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                property bool keyHeld: false
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.label
                                Accessible.description: modelData.detail + (modelData.dangerous ? ". " + I18n.t("Удерживайте пробел для подтверждения", "Hold Space to confirm") : "")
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

                                RowLayout {
                                    id: tileBody
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                                    MenuParts.SessionGlyph {
                                        kind: powerTile.modelData.kind
                                        ink: Theme.glassEnabled ? Theme.tileInk(false, false, false, powerTile.color) : Theme.readableInk(powerTile.actionInk, powerTile.color)
                                        Layout.preferredWidth: Math.round(21 * FontConfig.scale)
                                        Layout.preferredHeight: Layout.preferredWidth
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 2
                                        Text {
                                            Layout.fillWidth: true; text: powerTile.modelData.label; wrapMode: Text.Wrap
                                            color: Theme.tileInk(false, holdArea.containsMouse, false, powerTile.color)
                                            font.family: FontConfig.family; font.pixelSize: Math.round(13 * FontConfig.scale); font.weight: Font.DemiBold
                                        }
                                        Text {
                                            Layout.fillWidth: true; wrapMode: Text.Wrap
                                            text: !powerTile.enabled ? I18n.t("Недоступно в этом сеансе", "Unavailable in this session")
                                                  : holdTimer.running ? Math.round(100 * holdArea.holdProgress) + "%" : powerTile.modelData.detail
                                            color: Theme.tileInk(false, holdArea.containsMouse, true, powerTile.color)
                                            font.family: FontConfig.family; font.pixelSize: Math.round(10 * FontConfig.scale)
                                        }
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
