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
                            transform: Translate {
                                y: cc.currentPage === "colors" ? 0 : 10
                                Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }
                            Behavior on opacity { NumberAnimation { duration: cc.currentPage === "colors" ? 200 : 120; easing.type: Easing.OutCubic } }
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
                                    color: Theme.chipFill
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
                                            text: "«Автоподбор цветов» и пресеты обновляют кэш matugen-colors.json (XDG cache)."
                                            color: Theme.fgMuted
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 10
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Text { text: "Стиль интерфейса"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true }

                                Item {
                                    width: parent.width
                                    height: styleGrid.implicitHeight

                                    CCTileGrid {
                                        id: styleGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 114
                                        maxColumns: 3
                                        tileHeight: 46
                                        spacing: 10
                                        model: [
                                            { id: "glass", icon: "󰂵" },
                                            { id: "classic", icon: "󰘔" },
                                            { id: "obsidian", icon: "󰸉" }
                                        ]
                                        tileDelegate: CCTile {
                                            required property var modelData
                                            Layout.preferredWidth: styleGrid.tileWidth
                                            Layout.preferredHeight: styleGrid.tileHeight
                                            width: styleGrid.tileWidth
                                            height: styleGrid.tileHeight
                                            keyboardFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === (modelData.id === "glass" ? 0 : (modelData.id === "classic" ? 1 : 2))
                                            active: Theme.uiStyle === modelData.id
                                            icon: modelData.icon
                                            text: modelData.id === "glass" ? "Стекло" : (modelData.id === "classic" ? "Классика" : "Обсидиан")
                                            onClicked: Theme.setUiStyle(modelData.id)
                                        }
                                    }
                                }

                                Column {
                                    width: parent.width
                                    spacing: 8
                                    visible: Theme.uiStyle === "glass"
                                    opacity: visible ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 150 } }

                                    Rectangle {
                                        width: parent.width
                                        radius: 10
                                        color: Theme.chipFill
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

                                            Item {
                                                width: parent.width
                                                height: glassPresetGrid.implicitHeight

                                                CCTileGrid {
                                                    id: glassPresetGrid
                                                    anchors.top: parent.top
                                                    width: parent.width
                                                    minTileWidth: 85
                                                    tileHeight: 32
                                                    model: [
                                                        { id: "light", label: "Лёгкое" },
                                                        { id: "balanced", label: "Сбаланс." },
                                                        { id: "strong", label: "Яркое" }
                                                    ]
                                                    tileDelegate: Rectangle {
                                                        required property var modelData
                                                        Layout.preferredWidth: glassPresetGrid.tileWidth
                                                        Layout.preferredHeight: glassPresetGrid.tileHeight
                                                        width: glassPresetGrid.tileWidth
                                                        height: glassPresetGrid.tileHeight
                                                        radius: 14
                                                        property bool active: Theme.glassPreset === modelData.id
                                                        color: (active || gpMouse.containsMouse) ? Theme.emphasis(active, false, gpMouse.containsMouse) : Theme.bg
                                                        border.color: active ? Theme.accent : Theme.chipFillHover
                                                        border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 150 } }

                                                        Text {
                                                            anchors.fill: parent
                                                            anchors.margins: 4
                                                            horizontalAlignment: Text.AlignHCenter
                                                            verticalAlignment: Text.AlignVCenter
                                                            text: modelData.label
                                                            wrapMode: Text.Wrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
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
                                            GlassSlider { label: "Преломление"; value: Theme.glassRefraction; minVal: 0.0; maxVal: 1.0; onMoved: (v) => Theme.setGlassRefraction(v) }
                                            GlassSlider { label: "Сила размытия"; value: Theme.glassBlurStrength; minVal: 0.0; maxVal: 1.0; onMoved: (v) => Theme.setGlassBlurStrength(v) }
                                            GlassSlider { label: "Зерно"; value: Theme.glassNoise; minVal: 0.0; maxVal: 0.1; onMoved: (v) => Theme.setGlassNoise(v) }
                                            GlassSlider { label: "Кромка"; value: Theme.glassEdgeWidth; minVal: 8.0; maxVal: 32.0; onMoved: (v) => Theme.setGlassEdgeWidth(v) }
                                            GlassSlider { label: "Аберрация"; value: Theme.glassAberration; minVal: 0.0; maxVal: 1.5; onMoved: (v) => Theme.setGlassAberration(v) }

                                            Item {
                                                width: parent.width
                                                height: toggleGrid.implicitHeight

                                                CCTileGrid {
                                                    id: toggleGrid
                                                    anchors.top: parent.top
                                                    width: parent.width
                                                    minTileWidth: 125
                                                    tileHeight: 32
                                                    model: [
                                                        { id: "liquid", label: "Стекло" },
                                                        { id: "sheen", label: "Анимация" },
                                                        { id: "blur", label: "Размытие" }
                                                    ]
                                                    tileDelegate: Rectangle {
                                                        required property var modelData
                                                        Layout.preferredWidth: toggleGrid.tileWidth
                                                        Layout.preferredHeight: toggleGrid.tileHeight
                                                        width: toggleGrid.tileWidth
                                                        height: toggleGrid.tileHeight
                                                        radius: 14
                                                        property bool enabledFlag: modelData.id === "sheen" ? Theme.sheenEnabled : (modelData.id === "liquid" ? Theme.glassEnabledSetting : Theme.glassBlur)
                                                        color: (enabledFlag || toggleMouse.containsMouse) ? Theme.emphasis(enabledFlag, false, toggleMouse.containsMouse) : Theme.bg
                                                        border.color: Theme.chipFillHover
                                                        border.width: 1
                                                        Behavior on color { ColorAnimation { duration: 150 } }

                                                        Text {
                                                            anchors.fill: parent
                                                            anchors.margins: 4
                                                            horizontalAlignment: Text.AlignHCenter
                                                            verticalAlignment: Text.AlignVCenter
                                                            text: modelData.label + ": " + (enabledFlag ? "вкл" : "выкл")
                                                            wrapMode: Text.Wrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
                                                            color: enabledFlag ? Theme.bg : Theme.fg
                                                            font.family: "JetBrainsMono Nerd Font"
                                                            font.pixelSize: 10
                                                        }

                                                        MouseArea {
                                                            id: toggleMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                if (modelData.id === "sheen") Theme.setSheenEnabled(!Theme.sheenEnabled)
                                                                else if (modelData.id === "liquid") Theme.setGlassEnabled(!Theme.glassEnabledSetting)
                                                                else Theme.setGlassBlur(!Theme.glassBlur)
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text { text: "Matugen (автоподбор цветов)"; color: Theme.fg; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14; font.bold: true }

                                Item {
                                    width: parent.width
                                    height: dynamicGrid.implicitHeight

                                    CCTileGrid {
                                        id: dynamicGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 200
                                        maxColumns: 1
                                        tileHeight: 80
                                        model: cc.colorPresetsByMode("dynamic")
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            Layout.preferredWidth: dynamicGrid.tileWidth
                                            Layout.preferredHeight: dynamicGrid.tileHeight
                                            width: dynamicGrid.tileWidth
                                            height: dynamicGrid.tileHeight
                                            radius: 14
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === 3
                                            color: (cc.activeColorPreset === modelData.id || dynMouse.containsMouse) ? Theme.emphasis(cc.activeColorPreset === modelData.id, false, dynMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 8

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    text: "󰸉"
                                                    color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.accent
                                                    font.family: "JetBrainsMono Nerd Font"
                                                    font.pixelSize: 18
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: "waypaper · matugen"
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    width: 52
                                                    height: 24
                                                    radius: 12
                                                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === 4
                                                    color: cc.wallpaperColorMode === "dark" ? (cc.activeColorPreset === modelData.id ? Theme.bg : Theme.chipFill) : Theme.yellow
                                                    border.color: kbdFocused ? Theme.accent : Theme.chipFillHover
                                                    border.width: kbdFocused ? 2 : 1
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: cc.wallpaperColorMode === "dark" ? "Dark" : "Light"
                                                        color: cc.activeColorPreset === modelData.id && cc.wallpaperColorMode === "dark" ? Theme.fg : (cc.wallpaperColorMode === "light" ? Theme.bg : Theme.fg)
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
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

                                Item {
                                    width: parent.width
                                    height: darkGrid.implicitHeight

                                    CCTileGrid {
                                        id: darkGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 200
                                        tileHeight: 72
                                        model: cc.colorPresetsByMode("dark")
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            Layout.preferredWidth: darkGrid.tileWidth
                                            Layout.preferredHeight: darkGrid.tileHeight
                                            width: darkGrid.tileWidth
                                            height: darkGrid.tileHeight
                                            radius: 14
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === index + 5
                                            color: (cc.activeColorPreset === modelData.id || cpdMouse.containsMouse) ? Theme.emphasis(cc.activeColorPreset === modelData.id, false, cpdMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8

                                                Row {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    visible: modelData.kind === "custom"
                                                    spacing: 3

                                                    Repeater {
                                                        model: modelData.kind === "custom" ? ["#949494", "#aba884", "#6f9eb0"] : []
                                                        delegate: Rectangle {
                                                            required property var modelData
                                                            width: 14
                                                            height: 14
                                                            radius: 4
                                                            color: modelData
                                                            border.color: Theme.overlay
                                                            border.width: 1
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.alignment: Qt.AlignVCenter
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

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.kind === "custom" ? "Тёмная · #949494 #aba884 #6f9eb0" : ("Тёмная · " + modelData.seed)
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
                                                    }
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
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

                                Item {
                                    width: parent.width
                                    height: lightGrid.implicitHeight

                                    CCTileGrid {
                                        id: lightGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 200
                                        tileHeight: 72
                                        model: cc.colorPresetsByMode("light")
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            Layout.preferredWidth: lightGrid.tileWidth
                                            Layout.preferredHeight: lightGrid.tileHeight
                                            width: lightGrid.tileWidth
                                            height: lightGrid.tileHeight
                                            radius: 14
                                            property int kbdOffset: 5 + cc.colorPresetsByMode("dark").length
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === index + kbdOffset
                                            color: (cc.activeColorPreset === modelData.id || cplMouse.containsMouse) ? Theme.emphasis(cc.activeColorPreset === modelData.id, false, cplMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: 180 } }
                                            Behavior on border.color { ColorAnimation { duration: 180 } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8

                                                Rectangle {
                                                    Layout.alignment: Qt.AlignVCenter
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

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fg
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 12
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: "Светлая · " + modelData.seed
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.bg : Theme.fgMuted
                                                        font.family: "JetBrainsMono Nerd Font"
                                                        font.pixelSize: 10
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
                                    color: Theme.chipFill
                                    implicitHeight: noteCol.implicitHeight + 16

                                    Column {
                                        id: noteCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 4

                                        Text {
                                            width: parent.width
                                            text: "Стиль сохраняется в ui-style.json в XDG config. «Автоподбор цветов» берёт палитру из waypaper (matugen image, dark/light)."
                                            color: Theme.fgMuted
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 10
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }
                        }
