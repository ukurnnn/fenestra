import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageGeneral
    property var cc: null
    readonly property int quickColumns: quickGrid.columns
    readonly property int settingsColumns: settingsGrid.columns
                            anchors.fill: parent
                            opacity: cc.currentPage === "general" ? 1 : 0
                            visible: opacity > 0
                            transform: Translate {
                                y: cc.currentPage === "general" ? 0 : 10
                                Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }
                            Behavior on opacity { NumberAnimation { duration: cc.currentPage === "general" ? 200 : 120; easing.type: Easing.OutCubic } }
                            clip: true
                            contentWidth: width
                            contentHeight: genCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: genCol
                                width: parent.width
                                spacing: 10

                                Text { text: "Быстрые действия"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true }

                                Item {
                                    width: parent.width
                                    height: actionGrid.implicitHeight

                                    CCTileGrid {
                                        id: actionGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 120
                                        tileHeight: 84
                                        model: [
                                            { id: "layout" }
                                        ]
                                        tileDelegate: Rectangle {
                                            id: actionTile
                                            required property var modelData
                                            Layout.preferredWidth: actionGrid.tileWidth
                                            Layout.preferredHeight: actionGrid.tileHeight
                                            width: actionGrid.tileWidth
                                            height: actionGrid.tileHeight
                                            radius: 16
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "general" && cc.contentFocusIndex === 1
                                            property bool active: actionMouse.containsMouse || kbdFocused
                                            color: active ? Theme.emphasis(true, false, false) : Theme.chipFill
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: 150 } }

                                            Column {
                                                visible: actionGrid.tileWidth < 150
                                                anchors.centerIn: parent
                                                width: parent.width - 12
                                                spacing: 6
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: "󰌌"
                                                    color: actionTile.active ? Theme.onAccent : Theme.accent
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((22) * FontConfig.scale)}
                                                Text {
                                                    width: parent.width
                                                    text: "Раскладка: " + (NiriService.keyboardLayoutIdx === 0 ? "EN" : "RU")
                                                    color: actionTile.active ? Theme.onAccent : Theme.fgMuted
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                            }

                                            Row {
                                                visible: actionGrid.tileWidth >= 150
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 10
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 26
                                                    text: "󰌌"
                                                    color: actionTile.active ? Theme.onAccent : Theme.accent
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((26) * FontConfig.scale)}
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 36
                                                    text: "Раскладка: " + (NiriService.keyboardLayoutIdx === 0 ? "EN" : "RU")
                                                    color: actionTile.active ? Theme.onAccent : Theme.fgMuted
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }
                                            MouseArea {
                                                id: actionMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Quickshell.execDetached(["niri", "msg", "action", "switch-layout", "next"])
                                            }
                                        }
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: quickGrid.implicitHeight

                                    CCTileGrid {
                                        id: quickGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 96
                                        tileHeight: 84
                                        model: [
                                            { icon: "󰀻", label: "Приложения", idx: 2, action: function() { cc.openAndClose(cc.appLauncher) } },
                                            { icon: "󰅇", label: "Буфер", idx: 3, action: function() { cc.openAndClose(cc.clipboardMenu) } },
                                            { icon: "󰃭", label: "Календарь", idx: 4, action: function() { cc.openAndClose(cc.calendarPopup) } },
                                            { icon: "󰏘", label: "Тема", idx: 5, action: function() { cc.currentPage = "colors" } },
                                            { icon: "󰎆", label: "Плеер", idx: 6, action: function() { cc.openAndClose(cc.playerPopup) } },
                                            { icon: "󰐥", label: "Питание", idx: 7, action: function() { cc.openAndClose(cc.powerMenu) } }
                                        ]
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            Layout.preferredWidth: quickGrid.tileWidth
                                            Layout.preferredHeight: quickGrid.tileHeight
                                            width: quickGrid.tileWidth
                                            height: quickGrid.tileHeight
                                            radius: 14
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "general" && cc.contentFocusIndex === modelData.idx
                                            property bool active: gMouse.containsMouse || kbdFocused
                                            color: active ? Theme.emphasis(true, false, false) : Theme.chipFill
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            Behavior on color { ColorAnimation { duration: 150 } }

                                            Column {
                                                visible: quickGrid.tileWidth < 150
                                                anchors.centerIn: parent
                                                width: parent.width - 12
                                                spacing: 6
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: modelData.icon
                                                    color: active ? Theme.onAccent : Theme.accent
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((22) * FontConfig.scale)}
                                                Text {
                                                    width: parent.width
                                                    text: modelData.label
                                                    color: active ? Theme.onAccent : Theme.fgMuted
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                    horizontalAlignment: Text.AlignHCenter
                                                }
                                            }

                                            Row {
                                                visible: quickGrid.tileWidth >= 150
                                                anchors.fill: parent
                                                anchors.leftMargin: 14
                                                anchors.rightMargin: 14
                                                spacing: 10
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 26
                                                    text: modelData.icon
                                                    color: active ? Theme.onAccent : Theme.accent
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((26) * FontConfig.scale)}
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 36
                                                    text: modelData.label
                                                    color: active ? Theme.onAccent : Theme.fgMuted
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }
                                            MouseArea {
                                                id: gMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: modelData.action()
                                            }
                                        }
                                    }
                                }

                                Text { text: "Скриншоты и запись"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true }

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
                                                width: 120
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Папка скриншотов"
                                                color: Theme.fgMuted
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((10) * FontConfig.scale)
                                                elide: Text.ElideRight
                                            }

                                            TextField {
                                                id: shotDirField
                                                width: parent.width - 128
                                                height: 30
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
                                                width: 120
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "Папка записей"
                                                color: Theme.fgMuted
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((10) * FontConfig.scale)
                                                elide: Text.ElideRight
                                            }

                                            TextField {
                                                id: recordDirField
                                                width: parent.width - 128
                                                height: 30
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
                                            width: (parent.width - 12) / 2
                                            text: "󰖐 " + (cc.weatherModule ? (cc.weatherModule.weatherText + (cc.weatherModule.condition ? " · " + cc.weatherModule.condition : "")) : "--")
                                            color: Theme.fg
                                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: (parent.width - 12) / 2
                                            text: "󰖩 " + (cc.netConnType === "wifi" ? (cc.netSsid || "Wi-Fi") : (cc.netConnType === "ethernet" ? "Ethernet" : I18n.offline)) + (cc.netIpAddr ? " · " + cc.netIpAddr : "")
                                            color: Theme.fgMuted
                                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                Text { text: "Устройство"; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true }

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "general" && cc.contentFocusIndex === 0
                                    color: devHdrMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                    border.color: kbdFocused ? Theme.accent : Theme.chipFillHover
                                    border.width: kbdFocused ? 2 : 1
                                    implicitHeight: devHdrRow.implicitHeight + 16
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on border.color { ColorAnimation { duration: 150 } }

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
                                                text: cc.devHost !== "" ? cc.devHost : "Устройство"
                                                color: Theme.fg
                                                font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: (cc.devOs !== "" ? cc.devOs : "Система") + (cc.devArch !== "" ? " · " + cc.devArch : "") + (cc.devUptimeSec > 0 ? " · " + cc.formatUptimeSec(cc.devUptimeSec) : "")
                                                color: Theme.fgMuted
                                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                                elide: Text.ElideRight
                                            }
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: cc.devInfoLoading ? "󰑓" : "󰑐"
                                            color: devHdrMouse.containsMouse ? Theme.hoverAccent() : Theme.fgMuted
                                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                    }
                                    MouseArea { id: devHdrMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cc.refreshDeviceInfo() }
                                }

                                GridLayout {
                                    width: parent.width
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    Repeater {
                                        model: [
                                            { icon: "󰍛", label: "RAM", value: cc.devRamTotalKb > 0 ? (cc.devRamPct + "% · " + cc.formatKb(cc.devRamUsedKb) + "/" + cc.formatKb(cc.devRamTotalKb)) : "—", tint: cc.deviceUsageColor(cc.devRamPct) },
                                            { icon: "󰋊", label: "Диск /", value: cc.devDiskTotalKb > 0 ? (cc.devDiskPct + "% · " + cc.formatKb(cc.devDiskUsedKb) + "/" + cc.formatKb(cc.devDiskTotalKb)) : "—", tint: cc.deviceUsageColor(cc.devDiskPct) },
                                            { icon: "󰾴", label: "Подкачка", value: cc.devSwapTotalKb > 0 ? (cc.devSwapPct + "% · " + cc.formatKb(cc.devSwapUsedKb) + "/" + cc.formatKb(cc.devSwapTotalKb)) : "Не настроен", tint: cc.deviceUsageColor(cc.devSwapPct) },
                                            { icon: "󰏔", label: "Обновления", value: cc.devUpdatesCount < 0 ? "Недоступно" : (cc.devUpdatesCount + " доступно"), tint: cc.devUpdatesCount > 0 ? Theme.yellow : Theme.accent },
                                            { icon: "󰌽", label: "Ядро", value: cc.devKernel !== "" ? cc.devKernel : "—", tint: Theme.accent },
                                            { icon: "󰍹", label: "Сессия", value: (Quickshell.env("XDG_CURRENT_DESKTOP") || Quickshell.env("DESKTOP_SESSION") || "—") + (Quickshell.env("XDG_SESSION_TYPE") ? " · " + Quickshell.env("XDG_SESSION_TYPE") : ""), tint: Theme.accent }
                                        ]
                                        delegate: Rectangle {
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
                                                Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.icon; color: modelData.tint; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 28
                                                    spacing: 0
                                                    Text { width: parent.width; text: modelData.label; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale); elide: Text.ElideRight }
                                                    Text { width: parent.width; text: modelData.value; color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight }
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
                                                text: (cc.devCpu !== "" ? cc.devCpu : "—") + ((cc.devCpuCores > 0 || cc.devCpuThreads > 0) ? " (" + (cc.devCpuCores > 0 ? cc.devCpuCores + "c" : "") + (cc.devCpuCores > 0 && cc.devCpuThreads > 0 ? "/" : "") + (cc.devCpuThreads > 0 ? cc.devCpuThreads + "t" : "") + ")" : "")
                                                color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight
                                            }
                                        }

                                        Repeater {
                                            model: cc.devGpus && cc.devGpus.length > 0 ? cc.devGpus : []
                                            delegate: Row {
                                                required property var modelData
                                                width: hwInfoCol.width; spacing: 8
                                                Text { width: 70; text: "GPU"; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                Text { width: parent.width - 78; text: String(modelData); color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight }
                                            }
                                        }

                                        Row {
                                            width: parent.width; spacing: 8
                                            visible: cc.devGpuEdgeTemp >= 0 || cc.devGpuPowerW >= 0 || cc.devGpuSclkMhz >= 0 || cc.devGpuMclkMhz >= 0
                                            Text { width: 70; text: "GPU ст."; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                            Text {
                                                width: parent.width - 78
                                                text: {
                                                    var parts = []
                                                    if (cc.devGpuEdgeTemp >= 0) parts.push(Math.round(cc.devGpuEdgeTemp) + "°C")
                                                    if (cc.devGpuPowerW >= 0) parts.push(cc.devGpuPowerW.toFixed(1) + "W")
                                                    if (cc.devGpuSclkMhz >= 0) parts.push("SCLK " + Math.round(cc.devGpuSclkMhz))
                                                    if (cc.devGpuMclkMhz >= 0) parts.push("MCLK " + Math.round(cc.devGpuMclkMhz))
                                                    return parts.length > 0 ? parts.join(" · ") : "—"
                                                }
                                                color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); elide: Text.ElideRight
                                            }
                                        }

                                        Flow {
                                            width: parent.width
                                            spacing: 6
                                            visible: cc.devTemps && cc.devTemps.length > 0
                                            Text { width: 70; height: 16; verticalAlignment: Text.AlignVCenter; text: "Темп."; color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                                            Repeater {
                                                model: (cc.devTemps || []).slice(0, 6)
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    radius: 6
                                                    color: Theme.chipFillHover
                                                    implicitWidth: tLabel.implicitWidth + 10
                                                    implicitHeight: 18
                                                    Text {
                                                        id: tLabel
                                                        anchors.centerIn: parent
                                                        text: (modelData.label || "Датчик") + " " + Math.round(Number(modelData.value || 0)) + "°C"
                                                        color: (Number(modelData.value || 0) >= 85) ? Theme.red : ((Number(modelData.value || 0) >= 70) ? Theme.orange : Theme.fg)
                                                        font.family: FontConfig.family; font.pixelSize: Math.round((9) * FontConfig.scale)}
                                                }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    text: "Настройки"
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
                                        minTileWidth: 120
                                        maxColumns: 3
                                        tileHeight: 84
                                        model: [
                                            { icon: "󰆓", label: "Экспорт", idx: 8, action: function() { cc.exportSettings() } },
                                            { icon: "󰉋", label: "Импорт", idx: 9, action: function() { cc.openSettingsDialog("import") } },
                                            { icon: "󰆴", label: "Сброс", idx: 10, action: function() { cc.openSettingsDialog("reset") } }
                                        ]
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            Layout.preferredWidth: settingsGrid.tileWidth
                                            Layout.preferredHeight: settingsGrid.tileHeight
                                            width: settingsGrid.tileWidth
                                            height: settingsGrid.tileHeight
                                            radius: 14
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "general" && cc.contentFocusIndex === modelData.idx
                                            property bool active: settingsMouse.containsMouse || kbdFocused
                                            color: active ? Theme.emphasis(true, false, false) : Theme.chipFill
                                            border.color: Theme.chipFillHover
                                            border.width: 1
                                            opacity: cc.settingsBusy ? 0.65 : 1
                                            Behavior on color { ColorAnimation { duration: 150 } }
                                            Behavior on opacity { NumberAnimation { duration: 120 } }

                                            Column {
                                                visible: settingsGrid.tileWidth < 150
                                                anchors.centerIn: parent
                                                width: parent.width - 12
                                                spacing: 6
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: modelData.icon
                                                    color: active ? Theme.onAccent : Theme.accent
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((22) * FontConfig.scale)}
                                                Text {
                                                    width: parent.width
                                                    text: modelData.label
                                                    color: active ? Theme.onAccent : Theme.fgMuted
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
                                                    text: modelData.icon
                                                    color: active ? Theme.onAccent : (modelData.idx === 10 ? Theme.red : Theme.accent)
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((26) * FontConfig.scale)}
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 36
                                                    text: modelData.label
                                                    color: active ? Theme.onAccent : Theme.fgMuted
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }
                                            MouseArea {
                                                id: settingsMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                enabled: !cc.settingsBusy
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: modelData.action()
                                            }
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    visible: !cc.themeTransfer && cc.settingsBusy && cc.settingsDialogMode === ""
                                    text: "Сохранение резервной копии…"
                                    color: Theme.accent
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)}

                                Text {
                                    width: parent.width
                                    visible: !cc.themeTransfer && !cc.settingsBusy && cc.settingsStatus !== ""
                                    text: cc.settingsStatus
                                    color: cc.settingsStatusOk ? Theme.fgMuted : Theme.red
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                }
                            }
                        }
