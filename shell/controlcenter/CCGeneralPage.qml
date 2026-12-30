pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageGeneral
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageGeneral
        groups: [[deviceHeader], settingsGrid, quickGrid, actionGrid]
    }

    // Device data is a reading surface, not a collection of action tiles.
    // Long CPU names, kernel versions and localized values wrap instead of
    // inheriting a fixed card height or losing information at larger scales.
    component InfoRow: Item {
        id: infoRow
        property string label: ""
        property string value: "—"
        property color valueTint: Theme.fg
        width: parent.width
        readonly property real gap: Math.round(8 * FontConfig.scale)
        readonly property bool stacked: width < Math.round(176 * FontConfig.scale)
        readonly property real labelWidth: stacked ? width : Math.min(width * 0.39, Math.round(145 * FontConfig.scale))
        implicitHeight: stacked ? labelText.height + 2 + valueText.height : Math.max(labelText.height, valueText.height)
        height: implicitHeight

        Text {
            id: labelText
            width: infoRow.labelWidth
            text: infoRow.label
            textFormat: Text.PlainText
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            color: devicePanel.detailInk
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * FontConfig.scale)
        }
        Text {
            id: valueText
            x: infoRow.stacked ? 0 : labelText.width + infoRow.gap
            y: infoRow.stacked ? labelText.height + 2 : 0
            width: Math.max(0, infoRow.width - x)
            text: infoRow.value
            textFormat: Text.PlainText
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            color: Theme.glassEnabled ? devicePanel.ink : Theme.readableInk(infoRow.valueTint, devicePanel.color)
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * FontConfig.scale)
        }
    }
                            anchors.fill: parent
                            clip: true
                            contentWidth: width
                            contentHeight: genCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: genCol
                                width: parent.width
                                spacing: 10

                                Text { text: I18n.t("Скриншоты и запись", "Screenshots and recording"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true }

                                Rectangle {
                                    width: parent.width
                                    radius: CCDesign.rowRadius
                                    color: Theme.chipFill
                                    border.color: Theme.chipFillHover
                                    border.width: 1
                                    implicitHeight: shotCol.implicitHeight + 16

                                    Column {
                                        id: shotCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 8

                                        Row {
                                            width: parent.width
                                            spacing: 8

                                            Text {
                                                width: Math.min(parent.width * 0.4, Math.round(134 * FontConfig.scale))
                                                anchors.verticalCenter: parent.verticalCenter
                                                id: shotLabel
                                                text: I18n.t("Папка скриншотов", "Screenshot folder")
                                                color: Theme.fgMuted
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((10) * FontConfig.scale)
                                                wrapMode: Text.Wrap
                                            }

                                            TextField {
                                                id: shotDirField
                                                width: parent.width - shotLabel.width - parent.spacing
                                                height: Math.max(34, implicitHeight, shotLabel.implicitHeight)
                                                text: ScreenshotService.directory
                                                placeholderText: "~/Pictures/Screenshots"
                                                placeholderTextColor: Theme.fgMuted
                                                color: Theme.fg
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((10) * FontConfig.scale)
                                                selectByMouse: true
                                                background: Rectangle {
                                                    radius: 8
                                                    color: Theme.chipFillHover
                                                    border.color: shotDirField.activeFocus ? Theme.accent : Theme.chipFillHover
                                                    border.width: 1
                                                }
                                                onEditingFinished: {
                                                    ScreenshotService.setDirectory(text)
                                                    text = ScreenshotService.directory
                                                }
                                            }
                                        }

                                        Row {
                                            width: parent.width
                                            spacing: 8

                                            Text {
                                                width: Math.min(parent.width * 0.4, Math.round(134 * FontConfig.scale))
                                                anchors.verticalCenter: parent.verticalCenter
                                                id: recordLabel
                                                text: I18n.t("Папка записей", "Recording folder")
                                                color: Theme.fgMuted
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((10) * FontConfig.scale)
                                                wrapMode: Text.Wrap
                                            }

                                            TextField {
                                                id: recordDirField
                                                width: parent.width - recordLabel.width - parent.spacing
                                                height: Math.max(34, implicitHeight, recordLabel.implicitHeight)
                                                text: ScreenshotService.recordingDirectory
                                                placeholderText: "~/Videos/Screenrecords"
                                                placeholderTextColor: Theme.fgMuted
                                                color: Theme.fg
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((10) * FontConfig.scale)
                                                selectByMouse: true
                                                background: Rectangle {
                                                    radius: 8
                                                    color: Theme.chipFillHover
                                                    border.color: recordDirField.activeFocus ? Theme.accent : Theme.chipFillHover
                                                    border.width: 1
                                                }
                                                onEditingFinished: {
                                                    ScreenshotService.setRecordingDirectory(text)
                                                    text = ScreenshotService.recordingDirectory
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            visible: ScreenshotService.message !== ""
                                            text: ScreenshotService.message
                                            color: Theme.accent
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                        }
                                    }
                                }

                                Text { text: I18n.t("Устройство", "Device"); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true }

                                Rectangle {
                                    id: devicePanel
                                    width: parent.width
                                    radius: CCDesign.groupRadius
                                    color: Theme.tileFill(false, false)
                                    border.color: Theme.chipFillHover
                                    border.width: 1
                                    readonly property color ink: Theme.tileInk(false, false, false, color)
                                    readonly property color detailInk: Theme.tileInk(false, false, true, color)
                                    readonly property real inset: Math.round(10 * FontConfig.scale)
                                    implicitHeight: deviceInfo.implicitHeight + 2 * inset

                                    Column {
                                        id: deviceInfo
                                        anchors.fill: parent
                                        anchors.margins: devicePanel.inset
                                        spacing: Math.round(6 * FontConfig.scale)

                                        Rectangle {
                                            id: deviceHeader
                                            function activate() { pageGeneral.cc.refreshDeviceInfo() }
                                            width: parent.width
                                            radius: 8
                                            readonly property bool kbdFocused: pageGeneral.gridNavigation.focused && pageGeneral.cc.contentFocusIndex === 0
                                            readonly property color ink: devHdrMouse.containsMouse
                                                ? Theme.tileInk(false, true, false, color) : devicePanel.ink
                                            readonly property color detailInk: devHdrMouse.containsMouse
                                                ? Theme.tileInk(false, true, true, color) : devicePanel.detailInk
                                            color: devHdrMouse.containsMouse ? Theme.tileFill(false, true) : "transparent"
                                            border.color: kbdFocused ? Theme.controlFocusInk(devicePanel.color, devicePanel.ink) : "transparent"
                                            border.width: kbdFocused ? Theme.focusWidth : 0
                                            implicitHeight: devHdrRow.implicitHeight + 10
                                            Accessible.role: Accessible.Button
                                            Accessible.name: I18n.t("Обновить сведения об устройстве", "Refresh device information")
                                            Accessible.description: hostLabel.text + " · " + osLabel.text
                                            Accessible.onPressAction: deviceHeader.activate()
                                            Behavior on color { enabled: !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }

                                            Row {
                                                id: devHdrRow
                                                anchors.fill: parent
                                                anchors.margins: 5
                                                spacing: 8
                                                Text {
                                                    id: hostIcon
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: Math.round(32 * FontConfig.scale)
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: "󰌢"
                                                    color: deviceHeader.ink
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round(26 * FontConfig.scale)
                                                }
                                                Column {
                                                    width: Math.max(0, parent.width - hostIcon.width - refreshIcon.width - 2 * parent.spacing)
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 2
                                                    Text {
                                                        id: hostLabel
                                                        width: parent.width
                                                        text: pageGeneral.cc.devHost !== "" ? pageGeneral.cc.devHost : I18n.t("Устройство", "Device")
                                                        textFormat: Text.PlainText
                                                        color: deviceHeader.ink
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round(18 * FontConfig.scale)
                                                        font.bold: true
                                                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                    }
                                                    Text {
                                                        id: osLabel
                                                        width: parent.width
                                                        text: (pageGeneral.cc.devOs !== "" ? pageGeneral.cc.devOs : I18n.t("Система", "System")) + (pageGeneral.cc.devArch !== "" ? " · " + pageGeneral.cc.devArch : "") + (pageGeneral.cc.devUptimeSec > 0 ? " · " + pageGeneral.cc.formatUptimeSec(pageGeneral.cc.devUptimeSec) : "")
                                                        textFormat: Text.PlainText
                                                        color: deviceHeader.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round(11 * FontConfig.scale)
                                                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                    }
                                                }
                                                Text {
                                                    id: refreshIcon
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: Math.round(20 * FontConfig.scale)
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: pageGeneral.cc.devInfoLoading ? "󰑓" : "󰑐"
                                                    color: deviceHeader.ink
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round(14 * FontConfig.scale)
                                                }
                                            }
                                            MouseArea {
                                                id: devHdrMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: deviceHeader.activate()
                                            }
                                        }

                                        Rectangle { width: parent.width; height: 1; color: Theme.chipFillHover }

                                        Repeater {
                                            model: [
                                                { label: "RAM", value: pageGeneral.cc.devRamTotalKb > 0 ? (pageGeneral.cc.devRamPct + "% · " + pageGeneral.cc.formatKb(pageGeneral.cc.devRamUsedKb) + "/" + pageGeneral.cc.formatKb(pageGeneral.cc.devRamTotalKb)) : "—", tint: pageGeneral.cc.deviceUsageColor(pageGeneral.cc.devRamPct) },
                                                { label: I18n.t("Диск /", "Disk /"), value: pageGeneral.cc.devDiskTotalKb > 0 ? (pageGeneral.cc.devDiskPct + "% · " + pageGeneral.cc.formatKb(pageGeneral.cc.devDiskUsedKb) + "/" + pageGeneral.cc.formatKb(pageGeneral.cc.devDiskTotalKb)) : "—", tint: pageGeneral.cc.deviceUsageColor(pageGeneral.cc.devDiskPct) },
                                                { label: I18n.t("Подкачка", "Swap"), value: pageGeneral.cc.devSwapTotalKb > 0 ? (pageGeneral.cc.devSwapPct + "% · " + pageGeneral.cc.formatKb(pageGeneral.cc.devSwapUsedKb) + "/" + pageGeneral.cc.formatKb(pageGeneral.cc.devSwapTotalKb)) : I18n.t("Не настроен", "Not configured"), tint: pageGeneral.cc.deviceUsageColor(pageGeneral.cc.devSwapPct) },
                                                { label: I18n.t("Пакеты Pacman", "Pacman packages"), value: pageGeneral.cc.devUpdatesCount < 0 ? I18n.t("Недоступно", "Unavailable") : (pageGeneral.cc.devUpdatesCount + I18n.t(" доступно", " available")), tint: pageGeneral.cc.devUpdatesCount > 0 ? Theme.yellow : Theme.fg },
                                                { label: I18n.t("Ядро", "Kernel"), value: pageGeneral.cc.devKernel !== "" ? pageGeneral.cc.devKernel : "—", tint: Theme.fg },
                                                { label: I18n.t("Сессия", "Session"), value: (Quickshell.env("XDG_CURRENT_DESKTOP") || Quickshell.env("DESKTOP_SESSION") || "—") + (Quickshell.env("XDG_SESSION_TYPE") ? " · " + Quickshell.env("XDG_SESSION_TYPE") : ""), tint: Theme.fg }
                                            ]
                                            delegate: InfoRow {
                                                required property var modelData
                                                label: modelData.label
                                                value: modelData.value
                                                valueTint: modelData.tint
                                            }
                                        }

                                        Rectangle { width: parent.width; height: 1; color: Theme.chipFillHover }

                                        InfoRow {
                                            label: "CPU"
                                            value: (pageGeneral.cc.devCpu !== "" ? pageGeneral.cc.devCpu : "—") + ((pageGeneral.cc.devCpuCores > 0 || pageGeneral.cc.devCpuThreads > 0) ? " (" + (pageGeneral.cc.devCpuCores > 0 ? pageGeneral.cc.devCpuCores + "c" : "") + (pageGeneral.cc.devCpuCores > 0 && pageGeneral.cc.devCpuThreads > 0 ? "/" : "") + (pageGeneral.cc.devCpuThreads > 0 ? pageGeneral.cc.devCpuThreads + "t" : "") + ")" : "")
                                        }
                                        Repeater {
                                            model: pageGeneral.cc.devGpus && pageGeneral.cc.devGpus.length > 0 ? pageGeneral.cc.devGpus : []
                                            delegate: InfoRow {
                                                required property var modelData
                                                label: "GPU"
                                                value: String(modelData)
                                            }
                                        }
                                        InfoRow {
                                            label: I18n.t("Состояние GPU", "GPU state")
                                            visible: pageGeneral.cc.devGpuEdgeTemp >= 0 || pageGeneral.cc.devGpuPowerW >= 0 || pageGeneral.cc.devGpuSclkMhz >= 0 || pageGeneral.cc.devGpuMclkMhz >= 0
                                            value: {
                                                const parts = []
                                                if (pageGeneral.cc.devGpuEdgeTemp >= 0) parts.push(Math.round(pageGeneral.cc.devGpuEdgeTemp) + "°C")
                                                if (pageGeneral.cc.devGpuPowerW >= 0) parts.push(pageGeneral.cc.devGpuPowerW.toFixed(1) + "W")
                                                if (pageGeneral.cc.devGpuSclkMhz >= 0) parts.push("SCLK " + Math.round(pageGeneral.cc.devGpuSclkMhz))
                                                if (pageGeneral.cc.devGpuMclkMhz >= 0) parts.push("MCLK " + Math.round(pageGeneral.cc.devGpuMclkMhz))
                                                return parts.length > 0 ? parts.join(" · ") : "—"
                                            }
                                        }
                                        InfoRow {
                                            readonly property var sensors: (pageGeneral.cc.devTemps || []).slice(0, 6)
                                            visible: sensors.length > 0
                                            label: I18n.t("Температура", "Temperature")
                                            value: sensors.map(sensor => (sensor.label || I18n.t("Датчик", "Sensor")) + " " + Math.round(Number(sensor.value || 0)) + "°C").join(" · ")
                                            valueTint: sensors.some(sensor => Number(sensor.value || 0) >= 85) ? Theme.red
                                                : sensors.some(sensor => Number(sensor.value || 0) >= 70) ? Theme.orange : Theme.fg
                                        }
                                    }
                                }

                                Text {
                                    text: I18n.t("Резервная копия настроек", "Settings backup")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((13) * FontConfig.scale)
                                    font.bold: true
                                }

                                Item {
                                    width: parent.width
                                    height: settingsGrid.implicitHeight

                                    CCTileGrid {
                                        id: settingsGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: Math.round(106 * FontConfig.scale)
                                        maxTileWidth: Math.round(150 * FontConfig.scale)
                                        maxColumns: 3
                                        tileHeight: Math.max(42, Math.round(42 * FontConfig.scale))
                                        model: [
                                            { id: "export", icon: "󰆓", label: I18n.t("Экспорт", "Export"), action: function() { pageGeneral.cc.exportSettings() } },
                                            { id: "import", icon: "󰉋", label: I18n.t("Импорт", "Import"), action: function() { pageGeneral.cc.openSettingsDialog("import") } },
                                            { id: "reset", icon: "󰆴", label: I18n.t("Сброс", "Reset"), danger: true, action: function() { pageGeneral.cc.openSettingsDialog("reset") } }
                                        ]
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            id: settingsTile
                                            objectName: "cc-general-settings-" + modelData.id
                                            required property int index
                                            function activate() { if (enabled) modelData.action() }
                                            enabled: !pageGeneral.cc.settingsBusy
                                            Accessible.role: Accessible.Button
                                            Accessible.name: modelData.label
                                            Accessible.onPressAction: settingsTile.activate()
                                            Layout.minimumWidth: 0
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: Math.floor(settingsGrid.tileWidth)
                                            Layout.preferredHeight: settingsGrid.tileHeight
                                            radius: 14
                                            property bool kbdFocused: pageGeneral.gridNavigation.isFocused(settingsGrid, index)
                                            property bool active: settingsMouse.containsMouse || kbdFocused
                                            readonly property color ink: Theme.tileInk(active, false, true, color)
                                            readonly property color iconInk: active || Theme.glassEnabled ? ink
                                                : Theme.readableInk(modelData.danger ? Theme.red : Theme.accent, color)
                                            color: Theme.tileFill(active, false)
                                            border.color: kbdFocused ? ink : Theme.chipFillHover
                                            border.width: kbdFocused ? 2 : 1
                                            opacity: pageGeneral.cc.settingsBusy ? 0.65 : 1
                                            Behavior on color { enabled: !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }
                                            Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }

                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 6
                                                Text {
                                                    id: settingsIcon
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: Math.round(18 * FontConfig.scale)
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: settingsTile.modelData.icon
                                                    color: settingsTile.iconInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round(16 * FontConfig.scale)
                                                }
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: Math.max(0, parent.width - settingsIcon.width - parent.spacing)
                                                    text: settingsTile.modelData.label
                                                    color: settingsTile.ink
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round(11 * FontConfig.scale)
                                                    wrapMode: Text.Wrap
                                                    maximumLineCount: 2
                                                    elide: Text.ElideRight
                                                }
                                            }
                                            MouseArea {
                                                id: settingsMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                enabled: !pageGeneral.cc.settingsBusy
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: settingsTile.activate()
                                            }
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    visible: !pageGeneral.cc.themeTransfer && pageGeneral.cc.settingsBusy && pageGeneral.cc.settingsDialogMode === ""
                                    text: I18n.t("Сохранение резервной копии…", "Saving backup…")
                                    color: Theme.accent
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)}

                                Text {
                                    width: parent.width
                                    visible: !pageGeneral.cc.themeTransfer && !pageGeneral.cc.settingsBusy && pageGeneral.cc.settingsStatus !== ""
                                    text: pageGeneral.cc.settingsStatus
                                    color: pageGeneral.cc.settingsStatusOk ? Theme.fgMuted : Theme.red
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                }

                                Text {
                                    width: parent.width
                                    text: I18n.t("Ярлыки оболочки", "Shell shortcuts")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(13 * FontConfig.scale)
                                    font.bold: true
                                }

                                CCTileGrid {
                                    id: quickGrid
                                    width: parent.width
                                    minTileWidth: Math.round(106 * FontConfig.scale)
                                    maxTileWidth: Math.round(150 * FontConfig.scale)
                                    maxColumns: 3
                                    tileHeight: Math.max(38, Math.round(36 * FontConfig.scale))
                                    spacing: 6
                                        model: [
                                            { icon: "󰀻", label: I18n.t("Приложения", "Applications"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.appLauncher) } },
                                            { icon: "󰅇", label: I18n.t("Буфер", "Clipboard"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.clipboardMenu) } },
                                            { icon: "󰃭", label: I18n.t("Календарь", "Calendar"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.calendarPopup) } },
                                            { icon: "󰏘", label: I18n.t("Тема", "Theme"), action: function() { pageGeneral.cc.currentPage = "colors" } },
                                            { icon: "󰎆", label: I18n.t("Плеер", "Player"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.playerPopup) } },
                                            { icon: "󰐥", label: I18n.t("Питание", "Power"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.powerMenu) } }
                                        ]
                                    tileDelegate: CCAction {
                                        kind: CCAction.Link
                                        id: quickTile
                                        required property var modelData
                                        required property int index
                                        objectName: "cc-general-shortcut-" + index
                                        Layout.preferredWidth: quickGrid.tileWidth
                                        Layout.preferredHeight: quickGrid.tileHeight
                                        inlineContent: true
                                        icon: modelData.icon
                                        iconPixelSize: 14
                                        text: modelData.label
                                        keyboardFocused: pageGeneral.gridNavigation.isFocused(quickGrid, index)
                                        onClicked: modelData.action()
                                    }
                                }

                                CCTileGrid {
                                    id: actionGrid
                                    width: parent.width
                                    minTileWidth: Math.round(180 * FontConfig.scale)
                                    maxTileWidth: Math.round(320 * FontConfig.scale)
                                    tileHeight: Math.max(42, Math.round(40 * FontConfig.scale))
                                    model: [{ id: "layout" }]
                                    tileDelegate: CCTile {
                                        required property var modelData
                                        required property int index
                                        objectName: "cc-general-layout"
                                        Layout.preferredWidth: actionGrid.tileWidth
                                        Layout.preferredHeight: actionGrid.tileHeight
                                        inlineContent: true
                                        text: CompositorService.streamConnected
                                            ? I18n.t("Сменить раскладку · ", "Switch layout · ") + CompositorService.layoutLabel
                                            : I18n.t("Раскладка недоступна", "Keyboard layout unavailable")
                                        enabled: CompositorService.streamConnected
                                        keyboardFocused: pageGeneral.gridNavigation.isFocused(actionGrid, index)
                                        onClicked: CompositorService.nextLayout(pageGeneral.cc?.screen)
                                    }
                                }
                            }
                        }
