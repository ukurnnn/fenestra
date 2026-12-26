pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pagePower
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pagePower
        groups: [powerRows, updateLinks]
    }
                            anchors.fill: parent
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
                                    color: Theme.chipFill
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
                                            Text { text: "󰾅"; color: Theme.accent; font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale)}
                                            Text { Layout.fillWidth: true; text: I18n.t("Профиль питания", "Power profile"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true }
                                            Text { text: PowerProfileService.labelFor(PowerProfileService.current); color: Theme.accent; font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); font.bold: true }
                                        }

                                        Item {
                                            id: ccProfileSlider
                                            width: parent.width
                                            height: 44
                                            property var profiles: {
                                                var p = PowerProfileService.profiles || []
                                                var order = ["power-saver", "balanced", "performance"]
                                                var out = []
                                                for (let i = 0; i < order.length; i++) if (p.indexOf(order[i]) !== -1) out.push(order[i])
                                                return out.length > 0 ? out : p
                                            }
                                            property int count: Math.max(1, profiles.length)
                                            property int currentIndex: { var idx = profiles.indexOf(PowerProfileService.current); return idx >= 0 ? idx : 0 }

                                            Rectangle { anchors.fill: parent; radius: 12; color: Theme.glassEnabled ? Theme.chipFill : Theme.bg; border.color: Theme.chipFillHover; border.width: 1 }
                                            Rectangle {
                                                property real segW: ccProfileSlider.width / ccProfileSlider.count
                                                x: ccProfileSlider.currentIndex * segW + 3; y: 3; width: segW - 6; height: parent.height - 6
                                                radius: 10; color: Theme.accentButton(false)
                                                Behavior on x { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
                                            }
                                            Row {
                                                anchors.fill: parent
                                                Repeater {
                                                    model: ccProfileSlider.profiles
                                                    delegate: Item {
                                                        id: profileOption
                                                        required property var modelData
                                                        required property int index
                                                        width: ccProfileSlider.width / ccProfileSlider.count
                                                        height: ccProfileSlider.height
                                                        property bool active: ccProfileSlider.currentIndex === index
                                                        Column {
                                                            anchors.centerIn: parent; spacing: 1
                                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: PowerProfileService.iconFor(profileOption.modelData); color: profileOption.active ? Theme.accentInk : Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: PowerProfileService.labelFor(profileOption.modelData); color: profileOption.active ? Theme.accentInk : Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)}
                                                        }
                                                        MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: PowerProfileService.setProfile(profileOption.modelData) }
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: PowerProfileService.statusMessage
                                            color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Text {
                                    text: I18n.t("Управление сеансом", "Session controls")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(14 * FontConfig.scale)
                                    font.bold: true
                                }

                                Item {
                                    width: parent.width
                                    readonly property int rows: Math.ceil(5 / tiles.cols)
                                    height: rows * tiles.tileH + Math.max(0, rows - 1) * 10

                                    GridLayout {
                                        id: tiles
                                        anchors.top: parent.top
                                        width: Math.min(parent.width, cols * tileW + gap * (cols - 1))
                                        readonly property real tileW: Math.max(0, Math.min(Math.round(205 * FontConfig.scale),
                                            (parent.width - gap * (cols - 1)) / cols))
                                        // Real font metrics preserve two title/hint lines at large font scales.
                                        readonly property int tileH: Math.max(58, Math.ceil(2 * titleMetrics.height + 2 * holdMetrics.height + 14))
                                        readonly property int gap: 10
                                        readonly property int fitColumns: Math.max(1, Math.min(5, Math.floor((parent.width + gap) / (135 * FontConfig.scale + gap))))
                                        readonly property int cols: fitColumns >= 5 ? 5 : fitColumns >= 3 ? 3 : fitColumns
                                        columns: cols
                                        columnSpacing: gap
                                        rowSpacing: gap

                                        FontMetrics { id: titleMetrics; font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale) }
                                        FontMetrics { id: holdMetrics; font.family: FontConfig.family; font.pixelSize: Math.round(10 * FontConfig.scale) }

                                        Repeater {
                                            id: powerRows
                                            readonly property int columns: tiles.cols
                                            model: [
                                                { icon: "󰌾", label: I18n.t("Заблокировать", "Lock"), cmd: ["qs", "ipc", "call", "lock", "lock"], danger: false },
                                                { icon: "󰍃", label: I18n.t("Выйти из сессии", "Sign out"), cmd: CompositorService.logoutCommand, danger: true },
                                                { icon: "󰒲", label: I18n.t("Сон", "Sleep"), cmd: ["systemctl", "suspend"], danger: true },
                                                { icon: "󰜉", label: I18n.t("Перезагрузка", "Restart"), cmd: ["systemctl", "reboot"], danger: true },
                                                { icon: "󰐥", label: I18n.t("Выключение", "Shut down"), cmd: ["systemctl", "poweroff"], danger: true }
                                            ]
                                            delegate: Rectangle {
                                                id: powerTile
                                                function activate() {
                                                    // Destructive commands require a continuous pointer hold.
                                                    if (!modelData.danger && pHoldArea.enabled) {
                                                        pagePower.cc.visible = false
                                                        Quickshell.execDetached(modelData.cmd)
                                                    }
                                                }
                                                required property var modelData
                                                required property int index
                                                enabled: modelData.cmd.length > 0
                                                opacity: enabled ? 1 : 0.5
                                                Layout.preferredWidth: tiles.tileW
                                                width: tiles.tileW
                                                height: tiles.tileH
                                                Layout.preferredHeight: tiles.tileH
                                                radius: CCDesign.rowRadius
                                                color: pHoldArea.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                                border.color: (pagePower.cc.navZone === "content" && pagePower.cc.currentPage === "power" && pagePower.cc.contentFocusIndex === index) ? Theme.accent : (modelData.danger ? Qt.rgba(Theme.orange.r, Theme.orange.g, Theme.orange.b, 0.35) : Theme.chipFillHover)
                                                border.width: (pagePower.cc.navZone === "content" && pagePower.cc.currentPage === "power" && pagePower.cc.contentFocusIndex === index) ? 2 : 1
                                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                                clip: true

                                                Rectangle {
                                                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                                    width: parent.width * pHoldArea.holdProgress
                                                    radius: powerTile.radius
                                                    color: Qt.rgba(Theme.orange.r, Theme.orange.g, Theme.orange.b, 0.32)
                                                    visible: powerTile.modelData.danger
                                                }

                                                Row {
                                                    anchors.centerIn: parent
                                                    width: Math.max(0, parent.width - 14)
                                                    spacing: 6
                                                    Text {
                                                        id: powerGlyph
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: Math.round(20 * FontConfig.scale)
                                                        horizontalAlignment: Text.AlignHCenter
                                                        text: powerTile.modelData.icon
                                                        color: powerTile.modelData.danger ? Theme.red : Theme.fg
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round(16 * FontConfig.scale)
                                                    }
                                                    Column {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: Math.max(0, parent.width - powerGlyph.width - parent.spacing)
                                                        spacing: 2
                                                        Text {
                                                            width: parent.width
                                                            text: powerTile.modelData.label
                                                            color: Theme.fg
                                                            font.family: FontConfig.family
                                                            font.pixelSize: Math.round(11 * FontConfig.scale)
                                                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                            maximumLineCount: 2
                                                        }
                                                        Text {
                                                            visible: powerTile.modelData.danger
                                                            width: parent.width
                                                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                            maximumLineCount: 2
                                                            text: pHoldArea.pressed ? Math.round(pHoldArea.holdProgress * 100) + "%" : I18n.t("Удержать мышью", "Hold with mouse")
                                                            color: pHoldArea.pressed ? Theme.yellow : Theme.fgMuted
                                                            font.family: FontConfig.family
                                                            font.pixelSize: Math.round(10 * FontConfig.scale)
                                                        }
                                                    }
                                                }

                                                MouseArea {
                                                    id: pHoldArea
                                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    enabled: pagePower.cc.visible && pagePower.cc.currentPage === "power"
                                                    property real holdProgress: 0
                                                    property bool fired: false
                                                    property int holdMs: 900

                                                    onPressed: { fired = false; holdProgress = 0; if (powerTile.modelData.danger) pHoldTimer.restart() }
                                                    onReleased: {
                                                        if (powerTile.modelData.danger) { pHoldTimer.stop(); holdProgress = 0; return }
                                                        if (!fired) { fired = true; powerTile.activate() }
                                                    }
                                                    onCanceled: { pHoldTimer.stop(); holdProgress = 0; fired = false }

                                                    Timer {
                                                        id: pHoldTimer
                                                        interval: 16; repeat: true
                                                        onTriggered: {
                                                            if (!pHoldArea.enabled || !pHoldArea.pressed || !pHoldArea.containsMouse) { stop(); pHoldArea.holdProgress = 0; return }
                                                            pHoldArea.holdProgress = Math.min(1, pHoldArea.holdProgress + (16 / pHoldArea.holdMs))
                                                            if (pHoldArea.holdProgress >= 1 && !pHoldArea.fired) {
                                                                pHoldArea.fired = true; stop(); pagePower.cc.visible = false; Quickshell.execDetached(powerTile.modelData.cmd); pHoldArea.holdProgress = 0
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Update management lives on its own pages. Keep these
                                // small status links instead of two full overview cards.
                                CCTileGrid {
                                    id: updateLinks
                                    width: parent.width
                                    minTileWidth: Math.round(205 * FontConfig.scale)
                                    maxTileWidth: Math.round(315 * FontConfig.scale)
                                    maxColumns: 2
                                    tileHeight: Math.max(58, Math.round(57 * FontConfig.scale))
                                    spacing: 8
                                    model: [
                                        {
                                            route: "updates",
                                            label: I18n.t("Пакеты Pacman", "Pacman packages"),
                                            detail: UpdatesService.checking ? I18n.t("Идёт проверка…", "Checking…")
                                                : UpdatesService.errorText ? I18n.t("Проверка недоступна", "Check unavailable")
                                                : !UpdatesService.lastCheck ? I18n.t("Ещё не проверялось", "Not checked yet")
                                                : UpdatesService.hasUpdates ? I18n.t("Пакетов для обновления — ", "Packages to update — ") + UpdatesService.count + (UpdatesService.source === "pacman" ? I18n.t(" (локальная база)", " (local database)") : "")
                                                : UpdatesService.source === "pacman" ? I18n.t("В локальной базе обновлений нет", "No updates in the local database")
                                                : I18n.t("Все пакеты актуальны", "All packages are up to date")
                                        },
                                        {
                                            route: "shellupdates",
                                            label: I18n.t("Обновления Fenestra", "Fenestra updates"),
                                            detail: ShellUpdatesService.statusText
                                        }
                                    ]
                                    tileDelegate: CCAction {
                                        kind: CCAction.Link
                                        required property var modelData
                                        required property int index
                                        Layout.preferredWidth: updateLinks.tileWidth
                                        Layout.preferredHeight: updateLinks.tileHeight
                                        inlineContent: true
                                        icon: modelData.route === "updates" ? "󰚰" : "󰏖"
                                        text: modelData.label + " ›"
                                        subtext: modelData.detail
                                        Accessible.name: modelData.label
                                        keyboardFocused: pagePower.gridNavigation.isFocused(updateLinks, index)
                                        onClicked: pagePower.cc.selectPage(modelData.route)
                                    }
                                }
                            }
                        }
