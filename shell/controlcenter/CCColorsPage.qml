import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageColors
    property var cc: null

    // Match keyboard rows to the grids even when the last row is incomplete.
    function moveFocus(direction) {
        const rows = []
        function addGrid(start, grid) {
            for (let i = 0; i < grid.count; i += grid.columns)
                rows.push({ first: start + i, size: Math.min(grid.columns, grid.count - i) })
        }
        addGrid(0, styleGrid)
        rows.push({ first: 3, size: 1 }, { first: 4, size: 2 })
        addGrid(6, darkGrid)
        addGrid(6 + darkGrid.count, lightGrid)
        const index = cc.contentFocusIndex
        const row = rows.findIndex(r => index >= r.first && index < r.first + r.size)
        if (row < 0) return
        const col = index - rows[row].first
        if ((direction === "left" && !col) || (direction === "up" && !row)) {
            cc.navZone = "sidebar"
        } else if (direction === "left") {
            cc.contentFocusIndex--
        } else if (direction === "right") {
            if (col + 1 < rows[row].size) cc.contentFocusIndex++
        } else {
            const next = rows[row + (direction === "up" ? -1 : 1)]
            if (next) cc.contentFocusIndex = next.first + Math.min(col, next.size - 1)
        }
    }

    function revealFocus() {
        if (!cc || cc.currentPage !== "colors" || cc.navZone !== "content") return
        const i = cc.contentFocusIndex
        const item = i < 3 ? styleGrid.itemAt(i) : i === 3 ? motionTile
            : i < 6 ? dynamicGrid.itemAt(0) : i < 6 + darkGrid.count
            ? darkGrid.itemAt(i - 6) : lightGrid.itemAt(i - 6 - darkGrid.count)
        if (!item) return
        const top = contentItem.mapFromItem(item, 0, 0).y
        if (top < contentY + 4) contentY = Math.max(0, top - 4)
        else if (top + item.height > contentY + height - 4)
            contentY = Math.min(Math.max(0, contentHeight - height), top + item.height - height + 4)
    }

    Connections {
        target: pageColors.cc
        function onContentFocusIndexChanged() { pageColors.revealFocus() }
        function onNavZoneChanged() { pageColors.revealFocus() }
    }

                            anchors.fill: parent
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
                                    color: cc.groupFill
                                    implicitHeight: curSchemeCol.implicitHeight + 20

                                    Column {
                                        id: curSchemeCol
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 8

                                        Text {
                                            text: I18n.t("Текущая схема", "Current palette")
                                            color: cc.labelInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((13) * FontConfig.scale)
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

                                        RowLayout {
                                            width: parent.width
                                            spacing: 8
                                            Repeater {
                                                model: [I18n.t("Экспорт темы", "Export theme"), I18n.t("Импорт темы", "Import theme")]
                                                delegate: Rectangle {
                                                    required property int index
                                                    required property string modelData
                                                    Layout.fillWidth: true
                                                    implicitHeight: Math.max(32, 24 * FontConfig.scale)
                                                    radius: 10
                                                    enabled: !cc.settingsBusy && !cc.themeApplyBusy
                                                    opacity: enabled ? 1 : 0.6
                                                    color: actionMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                                    border.color: actionMouse.containsMouse ? Theme.accent : Theme.glassBorder
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: modelData
                                                        color: cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round(11 * FontConfig.scale)
                                                    }
                                                    MouseArea {
                                                        id: actionMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: index === 0 ? cc.exportSettings(true) : cc.openSettingsDialog("import-theme")
                                                    }
                                                }
                                            }
                                        }
                                        Text {
                                            width: parent.width
                                            visible: cc.themeTransfer && cc.settingsStatus !== ""
                                            text: cc.settingsStatus
                                            color: cc.settingsStatusOk ? cc.labelInk : Theme.red
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round(11 * FontConfig.scale)
                                            wrapMode: Text.WrapAnywhere
                                        }

                                        Rectangle {
                                            width: parent.width
                                            height: 32
                                            radius: 8
                                            visible: cc.themeApplyBusy || cc.themeApplyStatus !== "" || cc.themeApplyMessage !== ""
                                            color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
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
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale)}
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 24
                                                    text: cc.themeApplyMessage !== "" ? cc.themeApplyMessage : (cc.themeApplyBusy ? I18n.t("Применение темы...", "Applying theme…") : I18n.t("Тема применена", "Theme applied"))
                                                    color: cc.labelInk
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: I18n.t("В тему входят палитра, стиль стекла, шрифт и его размер. Обои останутся прежними.", "Themes include colors, glass settings, font and size. Your wallpaper stays unchanged.")
                                            color: cc.detailInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Text { text: I18n.t("Стиль интерфейса", "Interface style"); color: cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }

                                Item {
                                    width: parent.width
                                    height: styleGrid.implicitHeight

                                    CCTileGrid {
                                        id: styleGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: 114
                                        maxColumns: 3
                                        tileHeight: Math.max(52, Math.ceil(48 * FontConfig.scale))
                                        spacing: 10
                                        model: [
                                            { id: "glass", icon: "󰂵" },
                                            { id: "classic", icon: "󰘔" },
                                            { id: "material", icon: "󰸉" }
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
                                            text: modelData.id === "glass" ? I18n.t("Стекло", "Glass") : (modelData.id === "classic" ? I18n.t("Классика", "Classic") : "Material UI")
                                            onClicked: Theme.setUiStyle(modelData.id)
                                        }
                                    }
                                }

                                CCSwitch {
                                    id: motionTile
                                    width: parent.width
                                    text: I18n.t("Анимации интерфейса", "Interface animations")
                                    checked: Theme.motionEnabled
                                    keyboardFocused: cc.navZone === "content" && cc.contentFocusIndex === 3
                                    onToggled: Theme.setSheenEnabled(checked)
                                }

                                Column {
                                    width: parent.width
                                    spacing: 8
                                    visible: Theme.uiStyle === "glass"
                                    opacity: visible ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }

                                    Rectangle {
                                        width: parent.width
                                        radius: 10
                                        color: cc.groupFill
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
                                                    color: cc.detailInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((11) * FontConfig.scale)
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
                                                    color: cc.labelInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((10) * FontConfig.scale)}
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
                                                        { id: "light", label: I18n.t("Лёгкое", "Light") },
                                                        { id: "balanced", label: I18n.t("Сбаланс.", "Balanced") },
                                                        { id: "strong", label: I18n.t("Яркое", "Vivid") }
                                                    ]
                                                    tileDelegate: Rectangle {
                                                        required property var modelData
                                                        Layout.preferredWidth: glassPresetGrid.tileWidth
                                                        Layout.preferredHeight: glassPresetGrid.tileHeight
                                                        width: glassPresetGrid.tileWidth
                                                        height: glassPresetGrid.tileHeight
                                                        radius: 14
                                                        property bool active: Theme.glassPreset === modelData.id
                                                        color: (active || gpMouse.containsMouse) ? Theme.emphasis(active, false, gpMouse.containsMouse) : Theme.chipFill
                                                        border.color: active ? Theme.accent : Theme.chipFillHover
                                                        border.width: 1
                                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                                        Text {
                                                            anchors.fill: parent
                                                            anchors.margins: 4
                                                            horizontalAlignment: Text.AlignHCenter
                                                            verticalAlignment: Text.AlignVCenter
                                                            text: modelData.label
                                                            wrapMode: Text.Wrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
                                                            color: active ? Theme.accentInk : cc.labelInk
                                                            font.family: FontConfig.family
                                                            font.pixelSize: Math.round((10) * FontConfig.scale)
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

                                            GlassSlider { label: I18n.t("Прозрачность", "Transparency"); value: Theme.glassOpacity; minVal: 0.5; maxVal: 1.0; onMoved: (v) => Theme.setGlassOpacity(v) }
                                            GlassSlider { label: I18n.t("Блики", "Highlights"); value: Theme.glassHighlightStrength; minVal: 0.0; maxVal: 1.0; onMoved: (v) => Theme.setGlassHighlightStrength(v) }
                                            GlassSlider { label: I18n.t("Кромка", "Rim"); value: Theme.glassBorderStrength; minVal: 0.0; maxVal: 1.0; onMoved: (v) => Theme.setGlassBorderStrength(v) }

                                            Text {
                                                width: parent.width
                                                text: I18n.t("Автоконтраст меняет плотность стекла с учётом палитры и размытия.", "Auto contrast adjusts glass density to match the palette and blur.")
                                                color: cc.detailInk
                                                wrapMode: Text.Wrap
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((10) * FontConfig.scale)}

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
                                                        { id: "blur", label: I18n.t("Размытие", "Blur") },
                                                        { id: "adaptive", label: I18n.t("Автоконтраст", "Auto contrast") }
                                                    ]
                                                    tileDelegate: Rectangle {
                                                        required property var modelData
                                                        Layout.preferredWidth: toggleGrid.tileWidth
                                                        Layout.preferredHeight: toggleGrid.tileHeight
                                                        width: toggleGrid.tileWidth
                                                        height: toggleGrid.tileHeight
                                                        radius: 14
                                                        property bool enabledFlag: modelData.id === "adaptive" ? Theme.glassAdaptive : Theme.glassBlur
                                                        color: (enabledFlag || toggleMouse.containsMouse) ? Theme.emphasis(enabledFlag, false, toggleMouse.containsMouse) : Theme.chipFill
                                                        border.color: Theme.chipFillHover
                                                        border.width: 1
                                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                                        Text {
                                                            anchors.fill: parent
                                                            anchors.margins: 4
                                                            horizontalAlignment: Text.AlignHCenter
                                                            verticalAlignment: Text.AlignVCenter
                                                            text: modelData.label + ": " + (enabledFlag ? I18n.t("вкл", "on") : I18n.t("выкл", "off"))
                                                            wrapMode: Text.Wrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
                                                            color: enabledFlag ? Theme.accentInk : cc.labelInk
                                                            font.family: FontConfig.family
                                                            font.pixelSize: Math.round((10) * FontConfig.scale)}

                                                        MouseArea {
                                                            id: toggleMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                if (modelData.id === "adaptive") Theme.setGlassAdaptive(!Theme.glassAdaptive)
                                                                else Theme.setGlassBlur(!Theme.glassBlur)
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text { text: I18n.t("Matugen (автоподбор цветов)", "Matugen (automatic colors)"); color: cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }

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
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === 4
                                            color: (cc.activeColorPreset === modelData.id || dynMouse.containsMouse) ? Theme.emphasis(cc.activeColorPreset === modelData.id, false, dynMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: Theme.motionEnter } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.motionEnter } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 8
                                                spacing: 8

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    text: "󰸉"
                                                    color: cc.activeColorPreset === modelData.id ? Theme.accentInk : Theme.accent
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((18) * FontConfig.scale)}

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.accentInk : cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: "waypaper · matugen"
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.accentInk : cc.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                }

                                                Rectangle {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    width: 52
                                                    height: 24
                                                    radius: 12
                                                    property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === 5
                                                    color: cc.wallpaperColorMode === "dark" ? (cc.activeColorPreset === modelData.id ? Theme.bg : Theme.chipFill) : Theme.yellow
                                                    border.color: kbdFocused ? Theme.accent : Theme.chipFillHover
                                                    border.width: kbdFocused ? 2 : 1
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: cc.wallpaperColorMode === "dark" ? I18n.dark : I18n.light
                                                        color: cc.activeColorPreset === modelData.id && cc.wallpaperColorMode === "dark" ? cc.labelInk : (cc.wallpaperColorMode === "light" ? Theme.bg : cc.labelInk)
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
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
                                    Text { text: "󰖔"; color: cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                    Text { text: I18n.t("Тёмные темы", "Dark themes"); color: cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }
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
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === index + 6
                                            color: (cc.activeColorPreset === modelData.id || cpdMouse.containsMouse) ? Theme.emphasis(cc.activeColorPreset === modelData.id, false, cpdMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: Theme.motionEnter } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.motionEnter } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8

                                                Row {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    spacing: 3

                                                    Repeater {
                                                        model: cc.presetSwatches(modelData)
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

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.accentInk : cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: I18n.t("Тёмная · ", "Dark · ") + cc.presetSwatches(modelData).join(" ")
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.accentInk : cc.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    visible: cc.activeColorPreset === modelData.id
                                                    text: "󰄬"
                                                    color: Theme.accentInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((12) * FontConfig.scale)}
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
                                    Text { text: "󰖨"; color: Theme.yellow; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                    Text { text: I18n.t("Светлые темы", "Light themes"); color: cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }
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
                                            property int kbdOffset: 6 + cc.colorPresetsByMode("dark").length
                                            property bool kbdFocused: cc.navZone === "content" && cc.currentPage === "colors" && cc.contentFocusIndex === index + kbdOffset
                                            color: (cc.activeColorPreset === modelData.id || cplMouse.containsMouse) ? Theme.emphasis(cc.activeColorPreset === modelData.id, false, cplMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
                                            border.width: kbdFocused ? 2 : 1
                                            Behavior on color { ColorAnimation { duration: Theme.motionEnter } }
                                            Behavior on border.color { ColorAnimation { duration: Theme.motionEnter } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8

                                                Row {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    spacing: 3

                                                    Repeater {
                                                        model: cc.presetSwatches(modelData)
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

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.accentInk : cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: I18n.t("Светлая · ", "Light · ") + cc.presetSwatches(modelData).join(" ")
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: cc.activeColorPreset === modelData.id ? Theme.accentInk : cc.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    visible: cc.activeColorPreset === modelData.id
                                                    text: "󰄬"
                                                    color: Theme.accentInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((12) * FontConfig.scale)}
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
                                    color: cc.groupFill
                                    implicitHeight: noteCol.implicitHeight + 16

                                    Column {
                                        id: noteCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 4

                                        Text {
                                            width: parent.width
                                            text: I18n.t("Стиль сохраняется в ui-style.json в XDG config. «Автоподбор цветов» берёт палитру из waypaper (matugen image, dark/light).", "Style is saved in ui-style.json in XDG config. Automatic colors use the Waypaper palette via Matugen.")
                                            color: cc.detailInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }
                        }
