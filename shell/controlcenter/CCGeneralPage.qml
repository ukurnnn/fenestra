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
                                    radius: 12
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
                                    id: deviceHeader
                                    function activate() { pageGeneral.cc.refreshDeviceInfo() }
                                    width: parent.width
                                    radius: 12
                                    property bool kbdFocused: pageGeneral.cc.navZone === "content" && pageGeneral.cc.currentPage === "general" && pageGeneral.cc.contentFocusIndex === actionGrid.count + quickGrid.count
                                    color: devHdrMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                    border.color: kbdFocused ? Theme.accent : Theme.chipFillHover
                                    border.width: kbdFocused ? 2 : 1
                                    implicitHeight: devHdrRow.implicitHeight + 16
                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                    Row {
                                        id: devHdrRow
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 10
                                        Rectangle {
                                            width: 32; height: 32; radius: 8
                                            color: Theme.chipFillHover
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text { anchors.centerIn: parent; text: "󰌢"; color: Theme.accent; font.family: FontConfig.family; font.pixelSize: Math.round((16) * FontConfig.scale)}
                                        }
                                        Column {
                                            width: parent.width - 76
                                            spacing: 1
                                            Text {
                                                width: parent.width
                                                text: pageGeneral.cc.devHost !== "" ? pageGeneral.cc.devHost : I18n.t("Устройство", "Device")
                                                color: Theme.fg
                                                font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: (pageGeneral.cc.devOs !== "" ? pageGeneral.cc.devOs : I18n.t("Система", "System")) + (pageGeneral.cc.devArch !== "" ? " · " + pageGeneral.cc.devArch : "") + (pageGeneral.cc.devUptimeSec > 0 ? " · " + pageGeneral.cc.formatUptimeSec(pageGeneral.cc.devUptimeSec) : "")
                                                color: Theme.fgMuted
                                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                                elide: Text.ElideRight
                                            }
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: pageGeneral.cc.devInfoLoading ? "󰑓" : "󰑐"
                                            color: devHdrMouse.containsMouse ? Theme.hoverAccent() : Theme.fgMuted
                                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                    }
                                    MouseArea { id: devHdrMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: deviceHeader.activate() }
                                }

                                GridLayout {
                                    width: parent.width
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    Repeater {
                                        model: [
                                            { icon: "󰍛", label: "RAM", value: pageGeneral.cc.devRamTotalKb > 0 ? (pageGeneral.cc.devRamPct + "% · " + pageGeneral.cc.formatKb(pageGeneral.cc.devRamUsedKb) + "/" + pageGeneral.cc.formatKb(pageGeneral.cc.devRamTotalKb)) : "—", tint: pageGeneral.cc.deviceUsageColor(pageGeneral.cc.devRamPct) },
                                            { icon: "󰋊", label: I18n.t("Диск /", "Disk /"), value: pageGeneral.cc.devDiskTotalKb > 0 ? (pageGeneral.cc.devDiskPct + "% · " + pageGeneral.cc.formatKb(pageGeneral.cc.devDiskUsedKb) + "/" + pageGeneral.cc.formatKb(pageGeneral.cc.devDiskTotalKb)) : "—", tint: pageGeneral.cc.deviceUsageColor(pageGeneral.cc.devDiskPct) },
                                            { icon: "󰾴", label: I18n.t("Подкачка", "Swap"), value: pageGeneral.cc.devSwapTotalKb > 0 ? (pageGeneral.cc.devSwapPct + "% · " + pageGeneral.cc.formatKb(pageGeneral.cc.devSwapUsedKb) + "/" + pageGeneral.cc.formatKb(pageGeneral.cc.devSwapTotalKb)) : I18n.t("Не настроен", "Not configured"), tint: pageGeneral.cc.deviceUsageColor(pageGeneral.cc.devSwapPct) },
                                            { icon: "󰏔", label: I18n.t("Пакеты Pacman", "Pacman packages"), value: pageGeneral.cc.devUpdatesCount < 0 ? I18n.t("Недоступно", "Unavailable") : (pageGeneral.cc.devUpdatesCount + I18n.t(" доступно", " available")), tint: pageGeneral.cc.devUpdatesCount > 0 ? Theme.yellow : Theme.accent },
                                            { icon: "󰌽", label: I18n.t("Ядро", "Kernel"), value: pageGeneral.cc.devKernel !== "" ? pageGeneral.cc.devKernel : "—", tint: Theme.accent },
                                            { icon: "󰍹", label: I18n.t("Сессия", "Session"), value: (Quickshell.env("XDG_CURRENT_DESKTOP") || Quickshell.env("DESKTOP_SESSION") || "—") + (Quickshell.env("XDG_SESSION_TYPE") ? " · " + Quickshell.env("XDG_SESSION_TYPE") : ""), tint: Theme.accent }
                                        ]
                                        delegate: Rectangle {
                                            id: usageTile
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 46
                                            radius: 10
                                            color: Theme.chipFill
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8
                                                Text { anchors.verticalCenter: parent.verticalCenter; text: usageTile.modelData.icon; color: usageTile.modelData.tint; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 28
                                                    spacing: 0
                                                    Text { width: parent.width; text: usageTile.modelData.label; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale); elide: Text.ElideRight }
                                                    Text { width: parent.width; text: usageTile.modelData.value; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    color: Theme.chipFill
                                    border.color: Theme.chipFillHover
                                    border.width: 1
                                    implicitHeight: hwInfoCol.implicitHeight + 16

                                    Column {
                                        id: hwInfoCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 6

                                        Row {
                                            width: parent.width; spacing: 8
                                            Text { width: 70; text: "CPU"; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                            Text {
                                                width: parent.width - 78
                                                text: (pageGeneral.cc.devCpu !== "" ? pageGeneral.cc.devCpu : "—") + ((pageGeneral.cc.devCpuCores > 0 || pageGeneral.cc.devCpuThreads > 0) ? " (" + (pageGeneral.cc.devCpuCores > 0 ? pageGeneral.cc.devCpuCores + "c" : "") + (pageGeneral.cc.devCpuCores > 0 && pageGeneral.cc.devCpuThreads > 0 ? "/" : "") + (pageGeneral.cc.devCpuThreads > 0 ? pageGeneral.cc.devCpuThreads + "t" : "") + ")" : "")
                                                color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight
                                            }
                                        }

                                        Repeater {
                                            model: pageGeneral.cc.devGpus && pageGeneral.cc.devGpus.length > 0 ? pageGeneral.cc.devGpus : []
                                            delegate: Row {
                                                id: gpuRow
                                                required property var modelData
                                                width: hwInfoCol.width; spacing: 8
                                                Text { width: 70; text: "GPU"; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                Text { width: parent.width - 78; text: String(gpuRow.modelData); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight }
                                            }
                                        }

                                        Row {
                                            width: parent.width; spacing: 8
                                            visible: pageGeneral.cc.devGpuEdgeTemp >= 0 || pageGeneral.cc.devGpuPowerW >= 0 || pageGeneral.cc.devGpuSclkMhz >= 0 || pageGeneral.cc.devGpuMclkMhz >= 0
                                            Text { width: 70; text: I18n.t("GPU ст.", "GPU state"); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                            Text {
                                                width: parent.width - 78
                                                text: {
                                                    var parts = []
                                                    if (pageGeneral.cc.devGpuEdgeTemp >= 0) parts.push(Math.round(pageGeneral.cc.devGpuEdgeTemp) + "°C")
                                                    if (pageGeneral.cc.devGpuPowerW >= 0) parts.push(pageGeneral.cc.devGpuPowerW.toFixed(1) + "W")
                                                    if (pageGeneral.cc.devGpuSclkMhz >= 0) parts.push("SCLK " + Math.round(pageGeneral.cc.devGpuSclkMhz))
                                                    if (pageGeneral.cc.devGpuMclkMhz >= 0) parts.push("MCLK " + Math.round(pageGeneral.cc.devGpuMclkMhz))
                                                    return parts.length > 0 ? parts.join(" · ") : "—"
                                                }
                                                color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight
                                            }
                                        }

                                        Flow {
                                            width: parent.width
                                            spacing: 6
                                            visible: pageGeneral.cc.devTemps && pageGeneral.cc.devTemps.length > 0
                                            Text { width: 70; height: 16; verticalAlignment: Text.AlignVCenter; text: I18n.t("Темп.", "Temp."); color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                            Repeater {
                                                model: (pageGeneral.cc.devTemps || []).slice(0, 6)
                                                delegate: Rectangle {
                                                    id: temperatureTile
                                                    required property var modelData
                                                    radius: 6
                                                    color: Theme.chipFillHover
                                                    implicitWidth: tLabel.implicitWidth + 10
                                                    implicitHeight: 18
                                                    Text {
                                                        id: tLabel
                                                        anchors.centerIn: parent
                                                        text: (temperatureTile.modelData.label || I18n.t("Датчик", "Sensor")) + " " + Math.round(Number(temperatureTile.modelData.value || 0)) + "°C"
                                                        color: (Number(temperatureTile.modelData.value || 0) >= 85) ? Theme.red : ((Number(temperatureTile.modelData.value || 0) >= 70) ? Theme.orange : Theme.fg)
                                                        font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)}
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    text: I18n.t("Настройки", "Settings")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((13) * FontConfig.scale)
                                    font.bold: true
                                }

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    color: Theme.chipFill
                                    border.color: Theme.chipFillHover
                                    border.width: 1
                                    implicitHeight: stRow.implicitHeight + 16
                                    Row {
                                        id: stRow
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 12
                                        Text {
                                            id: weatherStatus
                                            visible: !!pageGeneral.cc.weatherModule && !!pageGeneral.cc.weatherModule.weatherText && !["N/A","--","—"].includes(pageGeneral.cc.weatherModule.weatherText)
                                            width: (parent.width - 12) / 2
                                            text: "󰖐 " + (pageGeneral.cc.weatherModule ? (pageGeneral.cc.weatherModule.weatherText + (pageGeneral.cc.weatherModule.condition ? " · " + pageGeneral.cc.weatherModule.condition : "")) : "--")
                                            color: Theme.fg
                                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: weatherStatus.visible ? (parent.width - 12) / 2 : parent.width
                                            text: "󰖩 " + (pageGeneral.cc.netConnType === "wifi" ? (pageGeneral.cc.netSsid || "Wi-Fi") : (pageGeneral.cc.netConnType === "ethernet" ? "Ethernet" : I18n.offline)) + (pageGeneral.cc.netIpAddr ? " · " + pageGeneral.cc.netIpAddr : "")
                                            color: Theme.fgMuted
                                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: settingsGrid.implicitHeight

                                    CCTileGrid {
                                        id: settingsGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 120
                                        maxColumns: 3
                                        tileHeight: 84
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
                                            function activate() { if (!pageGeneral.cc.settingsBusy) modelData.action() }
                                            Layout.preferredWidth: settingsGrid.tileWidth
                                            Layout.preferredHeight: settingsGrid.tileHeight
                                            width: settingsGrid.tileWidth
                                            height: settingsGrid.tileHeight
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

                                            Column {
                                                visible: settingsGrid.tileWidth < 150
                                                anchors.centerIn: parent
                                                width: parent.width - 12
                                                spacing: 6
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: settingsTile.modelData.icon
                                                    color: settingsTile.iconInk
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((22) * FontConfig.scale)}
                                                Text {
                                                    width: parent.width
                                                    text: settingsTile.modelData.label
                                                    color: settingsTile.ink
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                            }

                                            Row {
                                                visible: settingsGrid.tileWidth >= 150
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 10
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 26
                                                    text: settingsTile.modelData.icon
                                                    color: settingsTile.iconInk
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((26) * FontConfig.scale)}
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 36
                                                    text: settingsTile.modelData.label
                                                    color: settingsTile.ink
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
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
                                    minTileWidth: Math.round(122 * FontConfig.scale)
                                    maxColumns: 3
                                    tileHeight: Math.max(54, Math.round(49 * FontConfig.scale))
                                    spacing: 6
                                        model: [
                                            { icon: "󰀻", label: I18n.t("Приложения", "Applications"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.appLauncher) } },
                                            { icon: "󰅇", label: I18n.t("Буфер", "Clipboard"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.clipboardMenu) } },
                                            { icon: "󰃭", label: I18n.t("Календарь", "Calendar"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.calendarPopup) } },
                                            { icon: "󰏘", label: I18n.t("Тема", "Theme"), action: function() { pageGeneral.cc.currentPage = "colors" } },
                                            { icon: "󰎆", label: I18n.t("Плеер", "Player"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.playerPopup) } },
                                            { icon: "󰐥", label: I18n.t("Питание", "Power"), action: function() { pageGeneral.cc.openAndClose(pageGeneral.cc.powerMenu) } }
                                        ]
                                    tileDelegate: CCTile {
                                        id: quickTile
                                        required property var modelData
                                        required property int index
                                        objectName: "cc-general-shortcut-" + index
                                        Layout.preferredWidth: quickGrid.tileWidth
                                        Layout.preferredHeight: quickGrid.tileHeight
                                        icon: modelData.icon
                                        text: modelData.label
                                        iconPixelSize: 14
                                        keyboardFocused: pageGeneral.gridNavigation.isFocused(quickGrid, index)
                                        onClicked: modelData.action()
                                    }
                                }

                                CCTileGrid {
                                    id: actionGrid
                                    width: parent.width
                                    minTileWidth: 120
                                    tileHeight: Math.max(42, Math.round(40 * FontConfig.scale))
                                    model: [{ id: "layout" }]
                                    tileDelegate: CCTile {
                                        required property var modelData
                                        required property int index
                                        objectName: "cc-general-layout"
                                        Layout.preferredWidth: actionGrid.tileWidth
                                        Layout.preferredHeight: actionGrid.tileHeight
                                        text: CompositorService.streamConnected
                                            ? I18n.t("Сменить раскладку · ", "Switch layout · ") + CompositorService.layoutLabel
                                            : I18n.t("Раскладка недоступна", "Keyboard layout unavailable")
                                        enabled: CompositorService.streamConnected
                                        keyboardFocused: pageGeneral.gridNavigation.isFocused(actionGrid, index)
                                        onClicked: CompositorService.nextLayout()
                                    }
                                }
                            }
                        }
