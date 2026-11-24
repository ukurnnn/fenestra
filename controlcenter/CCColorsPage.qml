import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageColors
    property var cc: null
                            anchors.fill: parent
                            opacity: cc.currentPage === "colors" ? 1 : 0
                            visible: opacity > 0
                            transform: Translate { x: cc.currentPage === "colors" ? 0 : 12 }
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.InOutQuad } }
                            clip: true
                            contentWidth: width
                            contentHeight: colorsCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: colorsCol
                                width: parent.width
                                spacing: 14

                                Rectangle {
                                    width: parent.width
                                    radius: 12
                                    color: Theme.surface
                                    implicitHeight: curSchemeCol.implicitHeight + 20

                                    Column {
                                        id: curSchemeCol
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 8

                                        Text {
                                            text: "Текущая схема"
                                            color: Theme.fg
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 13
                                            font.bold: true
                                        }

                                        Row {
                                            spacing: 8

                                            Repeater {
                                                model: ["bg", "surface", "surface1", "overlay", "fg", "accent", "accent2", "green", "yellow", "orange", "red", "mauve"]

                                                delegate: Rectangle {
                                                    required property var modelData
                                                    width: 22
                                                    height: 22
                                                    radius: 6
                                                    color: Theme[modelData]
                                                    border.color: Theme.overlay
                                                    border.width: 1
                                                }
                                            }
                                        }

                                        Rectangle {
                                            width: parent.width
                                            height: 32
                                            radius: 8
                                            visible: cc.themeApplyBusy || cc.themeApplyStatus !== "" || cc.themeApplyMessage !== ""
                                            color: Theme.bg
                                            border.color: cc.themeApplyBusy ? Theme.accent : (cc.themeApplyStatus === "error" ? Theme.red : Theme.green)
                                            border.width: 1

                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: cc.themeApplyBusy ? "󰑓" : (cc.themeApplyStatus === "error" ? "󰅚" : "󰄬")
                                                    color: cc.themeApplyBusy ? Theme.accent : (cc.themeApplyStatus === "error" ? Theme.red : Theme.green)
                                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                                                }
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 24
                                                    text: cc.themeApplyMessage !== "" ? cc.themeApplyMessage : (cc.themeApplyBusy ? "Применение темы..." : "Тема применена")
                                                    color: Theme.fg
                                                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: "«Из обоев» и пресеты обновляют кэш matugen-colors.json (XDG cache)."
                                            color: Theme.fgMuted
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 10
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Text { text: "Стиль интерфейса"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true }

                                Row {
                                    width: parent.width
                                    spacing: 10

                                    Rectangle {
                                        width: (parent.width - 10) / 2
                                        height: 46
                                        radius: 12
                                        property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === 0
                                        color: Theme.glassEnabled ? Theme.accent : (glassStyleMouse.containsMouse ? Theme.surface : Theme.surface1)
                                        border.color: kbdFocused ? Theme.accent2 : (Theme.glassEnabled ? Theme.accent : Theme.surface)
                                        border.width: kbdFocused ? 2 : 1
                                        Behavior on color { ColorAnimation { duration: 180 } }
                                        Behavior on border.color { ColorAnimation { duration: 180 } }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 8
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "󰂵"; color: Theme.glassEnabled ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17 }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Стекло"; color: Theme.glassEnabled ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true }
                                        }

                                        MouseArea {
                                            id: glassStyleMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Theme.setGlassEnabled(true)
                                        }
                                    }

                                    Rectangle {
                                        width: (parent.width - 10) / 2
                                        height: 46
                                        radius: 12
                                        color: !Theme.glassEnabled ? Theme.accent : (classicStyleMouse.containsMouse ? Theme.surface : Theme.surface1)
                                        border.color: !Theme.glassEnabled ? Theme.accent : Theme.surface
                                        border.width: 1
                                        Behavior on color { ColorAnimation { duration: 180 } }
                                        Behavior on border.color { ColorAnimation { duration: 180 } }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 8
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "󰘔"; color: !Theme.glassEnabled ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 17 }
                                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Классика"; color: !Theme.glassEnabled ? Theme.bg : Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true }
                                        }

                                        MouseArea {
                                            id: classicStyleMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Theme.setGlassEnabled(false)
                                        }
                                    }
                                }

                                Column {
                                    width: parent.width
                                    spacing: 8
                                    visible: Theme.glassEnabled
                                    opacity: visible ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 150 } }

                                    Rectangle {
                                        width: parent.width
                                        radius: 10
                                        color: Theme.surface
                                        implicitHeight: glassTuneCol.implicitHeight + 16

                                        Column {
                                            id: glassTuneCol
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 8
                                            spacing: 8

                                            component GlassSlider: Row {
                                                id: gs
                                                required property string label
                                                required property real value
                                                required property real minVal
                                                required property real maxVal
                                                signal moved(real v)
                                                width: parent ? parent.width : 200
                                                height: 24
                                                spacing: 8
                                                Text {
                                                    width: 110
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: gs.label
                                                    color: Theme.fgMuted
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 11
                                                    elide: Text.ElideRight
                                                }
                                                Item {
                                                    id: track
                                                    width: parent.width - 170
                                                    height: 20
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    property real ratio: Math.max(0, Math.min(1, (gs.value - gs.minVal) / Math.max(0.0001, gs.maxVal - gs.minVal)))
                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: parent.width
                                                        height: 6
                                                        radius: 3
                                                        color: Theme.bg
                                                        Rectangle {
                                                            width: parent.width * track.ratio
                                                            height: parent.height
                                                            radius: 3
                                                            color: Theme.accent
                                                            Behavior on width { NumberAnimation { duration: 80 } }
                                                        }
                                                    }
                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        x: Math.max(0, Math.min(parent.width - width, parent.width * track.ratio - width / 2))
                                                        width: 12; height: 12; radius: 6
                                                        color: Theme.accent2
                                                        border.color: Theme.bg; border.width: 1
                                                    }
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        anchors.margins: -4
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        function setFrom(mx) {
                                                            var r = Math.max(0, Math.min(1, mx / Math.max(1, track.width)))
                                                            gs.moved(gs.minVal + r * (gs.maxVal - gs.minVal))
                                                        }
                                                        onPressed: (m) => setFrom(m.x)
                                                        onPositionChanged: (m) => { if (pressed) setFrom(m.x) }
                                                        onWheel: (w) => {
                                                            var step = (gs.maxVal - gs.minVal) * 0.05
                                                            gs.moved(Math.max(gs.minVal, Math.min(gs.maxVal, gs.value + (w.angleDelta.y > 0 ? step : -step))))
                                                        }
                                                    }
                                                }
                                                Text {
                                                    width: 44
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    horizontalAlignment: Text.AlignRight
                                                    text: Math.round(gs.value * 100) + "%"
                                                    color: Theme.fg
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 10
                                                }
                                            }

                                            Row {
                                                width: parent.width
                                                spacing: 8

                                                Repeater {
                                                    model: [
                                                        { id: "light", label: "Лёгкое" },
                                                        { id: "balanced", label: "Сбаланс." },
                                                        { id: "strong", label: "Яркое" },
                                                        { id: "obsidian", label: "Обсидиан" }
                                                    ]

                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        width: (glassTuneCol.width - 24) / 4
                                                        height: 28
                                                        radius: 8
                                                        property bool active: Theme.glassPreset === modelData.id
                                                        color: active ? Theme.accent : (gpMouse.containsMouse ? Theme.surface1 : Theme.bg)
                                                        border.color: active ? Theme.accent : Theme.surface1
                                                        border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 150 } }

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: modelData.label
                                                            color: active ? Theme.bg : Theme.fg
                                                            font.family: "JetBrainsMono Nerd Font"
                                                            font.pixelSize: 10
                                                            font.bold: active
                                                        }

                                                        MouseArea {
                                                            id: gpMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: Theme.applyGlassPreset(modelData.id)
                                                        }
                                                    }
                                                }
                                            }

                                            GlassSlider { label: "Прозрачность"; value: Theme.glassOpacity; minVal: 0.5; maxVal: 1.6; onMoved: (v) => Theme.setGlassOpacity(v) }
                                            GlassSlider { label: "Насыщенность"; value: Theme.glassTint; minVal: 0.4; maxVal: 1.8; onMoved: (v) => Theme.setGlassTint(v) }
                                            GlassSlider { label: "Блики"; value: Theme.glassHighlightStrength; minVal: 0.0; maxVal: 2.0; onMoved: (v) => Theme.setGlassHighlightStrength(v) }
                                            GlassSlider { label: "Рамки"; value: Theme.glassBorderStrength; minVal: 0.0; maxVal: 2.0; onMoved: (v) => Theme.setGlassBorderStrength(v) }

                                            Row {
                                                width: parent.width
                                                spacing: 10

                                                Rectangle {
                                                    width: (parent.width - 10) / 2
                                                    height: 32
                                                    radius: 8
                                                    color: Theme.sheenEnabled ? Theme.accent : (sheenMouse.containsMouse ? Theme.surface1 : Theme.bg)
                                                    border.color: Theme.surface1
                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "Анимация: " + (Theme.sheenEnabled ? "вкл" : "выкл")
                                                        color: Theme.sheenEnabled ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
                                                    }
                                                    MouseArea { id: sheenMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Theme.setSheenEnabled(!Theme.sheenEnabled) }
                                                }

                                                Rectangle {
                                                    width: (parent.width - 10) / 2
                                                    height: 32
                                                    radius: 8
                                                    color: Theme.glassBlur ? Theme.accent : (blurMouse.containsMouse ? Theme.surface1 : Theme.bg)
                                                    border.color: Theme.surface1
                                                    Behavior on color { ColorAnimation { duration: 150 } }
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "Размытие: " + (Theme.glassBlur ? "вкл" : "выкл")
                                                        color: Theme.glassBlur ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
                                                    }
                                                    MouseArea { id: blurMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Theme.setGlassBlur(!Theme.glassBlur) }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text { text: "Matugen (из обоев)"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true }

                                GridLayout {
                                    width: parent.width
                                    columns: 2
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    Repeater {
                                        model: cc.colorPresetsByMode("dynamic")

                                        delegate: Rectangle {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 72
                                            radius: 12
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === 1
                                            color: cc.activeColorPreset === modelData.id ? Theme.accent : (dynMouse.containsMouse ? Theme.surface : Theme.surface1)
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.surface)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            Column {
                                                anchors.fill: parent
                                                anchors.margins: 10
                                                spacing: 6

                                                Row {
                                                    width: parent.width
                                                    spacing: 10

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: "󰸉"
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.accent
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 18
                                                    }

                                                    Column {
                                                        width: parent.width - 90
                                                        spacing: 2
                                                        Text {
                                                            width: parent.width
                                                            text: modelData.name
                                                            color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fg
                                                            font.family: "JetBrainsMono Nerd Font"
                                                            font.pixelSize: 12
                                                            font.bold: true
                                                            elide: Text.ElideRight
                                                        }
                                                        Text {
                                                            width: parent.width
                                                            text: "waypaper · matugen"
                                                            color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fgMuted
                                                            font.family: "JetBrainsMono Nerd Font"
                                                            font.pixelSize: 10
                                                            elide: Text.ElideRight
                                                        }
                                                    }

                                                    Rectangle {
                                                        width: 52; height: 24; radius: 12
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === 2
                                                        color: cc.wallpaperColorMode === "dark" ? (cc.activeColorPreset === modelData.id ? Theme.bg : Theme.surface) : Theme.yellow
                                                        border.color: kbdFocused ? Theme.accent : Theme.surface1
                                                        border.width: kbdFocused ? 2 : 1
                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: cc.wallpaperColorMode === "dark" ? "Dark" : "Light"
                                                            color: cc.activeColorPreset === modelData.id && cc.wallpaperColorMode === "dark" ? Theme.fg : (cc.wallpaperColorMode === "light" ? Theme.bg : Theme.fg)
                                                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                cc.wallpaperColorMode = (cc.wallpaperColorMode === "dark" ? "light" : "dark")
                                                                cc.saveColorPresets()
                                                                if (cc.activeColorPreset === modelData.id) cc.applyColorPreset(modelData)
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: dynMouse
                                                anchors.fill: parent
                                                z: -1
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: cc.applyColorPreset(modelData)
                                            }
                                        }
                                    }
                                }

                                Row {
                                    spacing: 8
                                    Text { text: "󰖔"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                    Text { text: "Тёмные темы"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true }
                                }

                                GridLayout {
                                    width: parent.width
                                    columns: 2
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    Repeater {
                                        model: cc.colorPresetsByMode("dark")

                                        delegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 58
                                            radius: 12
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === index + 3
                                            color: cc.activeColorPreset === modelData.id ? Theme.accent : (cpdMouse.containsMouse ? Theme.surface : Theme.surface1)
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.surface)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 12
                                                spacing: 10

                                                Row {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 3
                                                    visible: modelData.kind === "custom"

                                                    Repeater {
                                                        model: modelData.kind === "custom" ? ["#949494", "#aba884", "#6f9eb0"] : []
                                                        delegate: Rectangle {
                                                            required property var modelData
                                                            width: 14; height: 14; radius: 4
                                                            color: modelData
                                                            border.color: Theme.overlay; border.width: 1
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 24
                                                    height: 24
                                                    radius: 7
                                                    visible: modelData.kind !== "custom"
                                                    color: modelData.seed
                                                    border.color: Theme.overlay
                                                    border.width: 1

                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: cc.activeColorPreset === modelData.id
                                                        text: "󰄬"
                                                        color: "#ffffff"
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                    }
                                                }

                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - (modelData.kind === "custom" ? 60 : 40)
                                                    spacing: 1

                                                    Text {
                                                        width: parent.width
                                                        text: modelData.name
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        width: parent.width
                                                        text: modelData.kind === "custom" ? "Тёмная · #949494 #aba884 #6f9eb0" : ("Тёмная · " + modelData.seed)
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: modelData.kind === "custom" && cc.activeColorPreset === modelData.id
                                                    text: "󰄬"
                                                    color: Theme.bg
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 12
                                                }
                                            }

                                            MouseArea {
                                                id: cpdMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: cc.applyColorPreset(modelData)
                                            }
                                        }
                                    }
                                }

                                Row {
                                    spacing: 8
                                    Text { text: "󰖨"; color: Theme.yellow; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
                                    Text { text: "Светлые темы"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true }
                                }

                                GridLayout {
                                    width: parent.width
                                    columns: 2
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    Repeater {
                                        model: cc.colorPresetsByMode("light")

                                        delegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 58
                                            radius: 12
                                            property int kbdOffset: 3 + cc.colorPresetsByMode("dark").length
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === index + kbdOffset
                                            color: cc.activeColorPreset === modelData.id ? Theme.accent : (cplMouse.containsMouse ? Theme.surface : Theme.surface1)
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.surface)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 12
                                                anchors.rightMargin: 12
                                                spacing: 10

                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 24
                                                    height: 24
                                                    radius: 7
                                                    color: modelData.seed
                                                    border.color: Theme.overlay
                                                    border.width: 1

                                                    Text {
                                                        anchors.centerIn: parent
                                                        visible: cc.activeColorPreset === modelData.id
                                                        text: "󰄬"
                                                        color: "#1e1e2e"
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                    }
                                                }

                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 40
                                                    spacing: 1

                                                    Text {
                                                        width: parent.width
                                                        text: modelData.name
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Text {
                                                        width: parent.width
                                                        text: "Светлая · " + modelData.seed
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: cplMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: cc.applyColorPreset(modelData)
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    radius: 10
                                    color: Theme.surface
                                    implicitHeight: noteCol.implicitHeight + 16

                                    Column {
                                        id: noteCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 4

                                        Text {
                                            width: parent.width
                                            text: "Стиль сохраняется в ui-style.json в XDG config. «Из обоев» берёт палитру из waypaper (matugen image, dark/light)."
                                            color: Theme.fgMuted
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 10
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }
                        }
