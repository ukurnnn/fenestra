import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageGeneral
    property var cc: null
                            anchors.fill: parent
                            opacity: cc.currentPage === "general" ? 1 : 0
                            visible: opacity > 0
                            transform: Translate { x: cc.currentPage === "general" ? 0 : 12 }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
                            clip: true
                            contentWidth: width
                            contentHeight: genCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: genCol
                                width: parent.width
                                spacing: 10

                                Text { text: "Быстрые действия"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true }

                                Item {
                                    width: parent.width
                                    readonly property int rows: Math.ceil(2 / tiles.cols)
                                    height: rows * 84 + Math.max(0, rows - 1) * 10

                                    GridLayout {
                                        id: tiles
                                        anchors.top: parent.top
                                        width: parent.width
                                        readonly property int minTileW: 120
                                        readonly property int tileH: 84
                                        readonly property int gap: 10
                                        readonly property int cols: Math.max(1, Math.min(2, Math.floor((width + gap) / (minTileW + gap))))
                                        readonly property real tileW: (width - (cols - 1) * gap) / cols
                                        columns: cols
                                        columnSpacing: gap
                                        rowSpacing: gap

                                        Item {
                                            Layout.preferredWidth: tiles.tileW
                                            Layout.preferredHeight: tiles.tileH
                                            Rectangle {
                                                id: cafTile
                                                width: tiles.tileW; height: tiles.tileH; radius: 16
                                                property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "general" && cc.contentFocusIndex === 1
                                                property bool inhibited: cc.caffeineModule && cc.caffeineModule.isInhibited
                                                property bool active: cafMouse.containsMouse || kbdFocused || inhibited
                                                color: active ? (inhibited ? Theme.yellow : Theme.accent) : Theme.surface
                                                border.color: Theme.surface1
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                Column {
                                                    visible: tiles.tileW < 150
                                                    anchors.centerIn: parent
                                                    width: parent.width - 12
                                                    spacing: 6
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: cafTile.inhibited ? "󰅶" : "󰾪"
                                                        color: cafTile.active ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22
                                                    }
                                                    Text {
                                                        width: parent.width
                                                        text: cafTile.inhibited ? "Кофеин: вкл" : "Кофеин: выкл"
                                                        color: cafTile.active ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                        horizontalAlignment: Text.AlignHCenter
                                                    }
                                                }

                                                Row {
                                                    visible: tiles.tileW >= 150
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 14
                                                    anchors.rightMargin: 14
                                                    spacing: 10
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 26
                                                        text: cafTile.inhibited ? "󰅶" : "󰾪"
                                                        color: cafTile.active ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 26
                                                    }
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width - 36
                                                        text: cafTile.inhibited ? "Кофеин: вкл" : "Кофеин: выкл"
                                                        color: cafTile.active ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                                MouseArea { id: cafMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (cc.caffeineModule) cc.caffeineModule.toggle() } }
                                            }
                                        }

                                        Item {
                                            Layout.preferredWidth: tiles.tileW
                                            Layout.preferredHeight: tiles.tileH
                                            Rectangle {
                                                id: layTile
                                                width: tiles.tileW; height: tiles.tileH; radius: 16
                                                property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "general" && cc.contentFocusIndex === 2
                                                property bool active: layoutMouse.containsMouse || kbdFocused
                                                color: active ? Theme.accent : Theme.surface
                                                border.color: Theme.surface1
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                Column {
                                                    visible: tiles.tileW < 150
                                                    anchors.centerIn: parent
                                                    width: parent.width - 12
                                                    spacing: 6
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: "󰌌"
                                                        color: layTile.active ? Theme.bg : Theme.accent
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22
                                                    }
                                                    Text {
                                                        width: parent.width
                                                        text: "Раскладка: " + (NiriService.keyboardLayoutIdx === 0 ? "EN" : "RU")
                                                        color: layTile.active ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                        horizontalAlignment: Text.AlignHCenter
                                                    }
                                                }

                                                Row {
                                                    visible: tiles.tileW >= 150
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 14
                                                    anchors.rightMargin: 14
                                                    spacing: 10
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 26
                                                        text: "󰌌"
                                                        color: layTile.active ? Theme.bg : Theme.accent
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 26
                                                    }
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width - 36
                                                        text: "Раскладка: " + (NiriService.keyboardLayoutIdx === 0 ? "EN" : "RU")
                                                        color: layTile.active ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                                MouseArea { id: layoutMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["niri", "msg", "action", "switch-layout", "next"]) }
                                            }
                                        }
                                    }
                                }

                                Item {
                                    width: parent.width
                                    readonly property int rows: Math.ceil(quickRep.count / quickFlow.cols)
                                    height: rows * 84 + Math.max(0, rows - 1) * 10

                                    GridLayout {
                                        id: quickFlow
                                        anchors.top: parent.top
                                        width: parent.width
                                        readonly property int minTileW: 96
                                        readonly property int tileH: 84
                                        readonly property int gap: 10
                                        readonly property int cols: Math.max(1, Math.min(quickRep.count, Math.floor((width + gap) / (minTileW + gap))))
                                        readonly property real tileW: (width - (cols - 1) * gap) / cols
                                        columns: cols
                                        columnSpacing: gap
                                        rowSpacing: gap

                                        Repeater {
                                            id: quickRep
                                            model: [
                                                { icon: "󰀻", label: "Приложения", idx: 3, action: function() { cc.openAndClose(cc.appLauncher) } },
                                                { icon: "󰅇", label: "Буфер", idx: 4, action: function() { cc.openAndClose(cc.clipboardMenu) } },
                                                { icon: "󰃭", label: "Календарь", idx: 5, action: function() { cc.openAndClose(cc.calendarPopup) } },
                                                { icon: "󰏘", label: "Цвета", idx: 6, action: function() { cc.currentPage = "colors" } },
                                                { icon: "󰎆", label: "Плеер", idx: 7, action: function() { cc.openAndClose(cc.playerPopup) } },
                                                { icon: "󰐥", label: "Питание", idx: 8, action: function() { cc.openAndClose(cc.powerMenu) } }
                                            ]
                                            delegate: Rectangle {
                                                required property var modelData
                                                width: quickFlow.tileW; height: quickFlow.tileH; radius: 14
                                                property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "general" && cc.contentFocusIndex === modelData.idx
                                                property bool active: gMouse.containsMouse || kbdFocused
                                                color: active ? Theme.accent : Theme.surface
                                                border.color: Theme.surface1
                                                border.width: 1
                                                Behavior on color { ColorAnimation { duration: 150 } }
                                                Column {
                                                    visible: quickFlow.tileW < 150
                                                    anchors.centerIn: parent
                                                    width: parent.width - 12
                                                    spacing: 6
                                                    Text {
                                                        anchors.horizontalCenter: parent.horizontalCenter
                                                        text: modelData.icon
                                                        color: active ? Theme.bg : Theme.accent
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 22
                                                    }
                                                    Text {
                                                        width: parent.width
                                                        text: modelData.label
                                                        color: active ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                        horizontalAlignment: Text.AlignHCenter
                                                    }
                                                }

                                                Row {
                                                    visible: quickFlow.tileW >= 150
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 14
                                                    anchors.rightMargin: 14
                                                    spacing: 10
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 26
                                                        text: modelData.icon
                                                        color: active ? Theme.bg : Theme.accent
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 26
                                                    }
                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width - 36
                                                        text: modelData.label
                                                        color: active ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                                MouseArea { id: gMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modelData.action() }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    color: Theme.surface
                                    border.color: Theme.surface1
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
                                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: (parent.width - 12) / 2
                                            text: "󰖩 " + (cc.netConnType === "wifi" ? (cc.netSsid || "Wi-Fi") : (cc.netConnType === "ethernet" ? "Ethernet" : "Offline")) + (cc.netIpAddr ? " · " + cc.netIpAddr : "")
                                            color: Theme.fgMuted
                                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                Text { text: "Устройство"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true }

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "general" && cc.contentFocusIndex === 0
                                    color: devHdrMouse.containsMouse ? Theme.surface1 : Theme.surface
                                    border.color: kbdFocused ? Theme.accent : Theme.surface1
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
                                            color: Theme.surface1
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text { anchors.centerIn: parent; text: "󰌢"; color: Theme.accent; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16 }
                                        }
                                        Column {
                                            width: parent.width - 76
                                            spacing: 1
                                            Text {
                                                width: parent.width
                                                text: cc.devHost !== "" ? cc.devHost : "Устройство"
                                                color: Theme.fg
                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                width: parent.width
                                                text: (cc.devOs !== "" ? cc.devOs : "Система") + (cc.devArch !== "" ? " · " + cc.devArch : "") + (cc.devUptimeSec > 0 ? " · " + cc.formatUptimeSec(cc.devUptimeSec) : "")
                                                color: Theme.fgMuted
                                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: cc.devInfoLoading ? "󰑓" : "󰑐"
                                            color: devHdrMouse.containsMouse ? Theme.accent : Theme.fgMuted
                                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
                                        }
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
                                            { icon: "󰾴", label: "Swap", value: cc.devSwapTotalKb > 0 ? (cc.devSwapPct + "% · " + cc.formatKb(cc.devSwapUsedKb) + "/" + cc.formatKb(cc.devSwapTotalKb)) : "Не настроен", tint: cc.deviceUsageColor(cc.devSwapPct) },
                                            { icon: "󰏔", label: "Обновления", value: cc.devUpdatesCount < 0 ? "Недоступно" : (cc.devUpdatesCount + " доступно"), tint: cc.devUpdatesCount > 0 ? Theme.yellow : Theme.accent },
                                            { icon: "󰌽", label: "Ядро", value: cc.devKernel !== "" ? cc.devKernel : "—", tint: Theme.accent },
                                            { icon: "󰍹", label: "Сессия", value: (Quickshell.env("XDG_CURRENT_DESKTOP") || Quickshell.env("DESKTOP_SESSION") || "—") + (Quickshell.env("XDG_SESSION_TYPE") ? " · " + Quickshell.env("XDG_SESSION_TYPE") : ""), tint: Theme.accent }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 46
                                            radius: 10
                                            color: Theme.surface
                                            border.color: Theme.surface1
                                            border.width: 1
                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8
                                                Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.icon; color: modelData.tint; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 28
                                                    spacing: 0
                                                    Text { width: parent.width; text: modelData.label; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9; elide: Text.ElideRight }
                                                    Text { width: parent.width; text: modelData.value; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight }
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    color: Theme.surface
                                    border.color: Theme.surface1
                                    border.width: 1
                                    implicitHeight: hwInfoCol.implicitHeight + 16

                                    Column {
                                        id: hwInfoCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 6

                                        Row {
                                            width: parent.width; spacing: 8
                                            Text { width: 70; text: "CPU"; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                            Text {
                                                width: parent.width - 78
                                                text: (cc.devCpu !== "" ? cc.devCpu : "—") + ((cc.devCpuCores > 0 || cc.devCpuThreads > 0) ? " (" + (cc.devCpuCores > 0 ? cc.devCpuCores + "c" : "") + (cc.devCpuCores > 0 && cc.devCpuThreads > 0 ? "/" : "") + (cc.devCpuThreads > 0 ? cc.devCpuThreads + "t" : "") + ")" : "")
                                                color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight
                                            }
                                        }

                                        Repeater {
                                            model: cc.devGpus && cc.devGpus.length > 0 ? cc.devGpus : []
                                            delegate: Row {
                                                required property var modelData
                                                width: hwInfoCol.width; spacing: 8
                                                Text { width: 70; text: "GPU"; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                                Text { width: parent.width - 78; text: String(modelData); color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight }
                                            }
                                        }

                                        Row {
                                            width: parent.width; spacing: 8
                                            visible: cc.devGpuEdgeTemp >= 0 || cc.devGpuPowerW >= 0 || cc.devGpuSclkMhz >= 0 || cc.devGpuMclkMhz >= 0
                                            Text { width: 70; text: "GPU ст."; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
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
                                                color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; elide: Text.ElideRight
                                            }
                                        }

                                        Flow {
                                            width: parent.width
                                            spacing: 6
                                            visible: cc.devTemps && cc.devTemps.length > 0
                                            Text { width: 70; height: 16; verticalAlignment: Text.AlignVCenter; text: "Темп."; color: Theme.fgMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10 }
                                            Repeater {
                                                model: (cc.devTemps || []).slice(0, 6)
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    radius: 6
                                                    color: Theme.surface1
                                                    implicitWidth: tLabel.implicitWidth + 10
                                                    implicitHeight: 18
                                                    Text {
                                                        id: tLabel
                                                        anchors.centerIn: parent
                                                        text: (modelData.label || "Sensor") + " " + Math.round(Number(modelData.value || 0)) + "°C"
                                                        color: (Number(modelData.value || 0) >= 85) ? Theme.red : ((Number(modelData.value || 0) >= 70) ? Theme.orange : Theme.fg)
                                                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
