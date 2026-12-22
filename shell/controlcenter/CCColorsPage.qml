pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageColors
    property var cc: null

    // Resolve delegates on demand. A language change can replace them without changing count.
    readonly property QtObject dynamicActions: QtObject {
        readonly property int columns: 2
        readonly property int count: dynamicGrid.count * columns
        function itemAt(i) {
            const tile = dynamicGrid.itemAt(Math.floor(i / columns))
            return i % columns ? tile?.modeButton : tile
        }
    }
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageColors
        groups: [styleGrid, [motionTile], pageColors.dynamicActions, darkGrid, lightGrid]
    }
    readonly property int presetStart: styleGrid.count + 1 + dynamicActions.count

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
                                    color: pageColors.cc.groupFill
                                    implicitHeight: curSchemeCol.implicitHeight + 20

                                    Column {
                                        id: curSchemeCol
                                        anchors.fill: parent
                                        anchors.margins: 10
                                        spacing: 8

                                        Text {
                                            text: I18n.t("Текущая схема", "Current palette")
                                            color: pageColors.cc.labelInk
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
                                                    id: transferButton
                                                    required property string modelData
                                                    Layout.fillWidth: true
                                                    implicitHeight: Math.max(32, 24 * FontConfig.scale)
                                                    radius: 10
                                                    enabled: !pageColors.cc.settingsBusy && !pageColors.cc.themeApplyBusy
                                                    opacity: enabled ? 1 : 0.6
                                                    color: actionMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                                    border.color: actionMouse.containsMouse ? Theme.accent : Theme.glassBorder
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: transferButton.modelData
                                                        color: pageColors.cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round(11 * FontConfig.scale)
                                                    }
                                                    MouseArea {
                                                        id: actionMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: transferButton.index === 0 ? pageColors.cc.exportSettings(true) : pageColors.cc.openSettingsDialog("import-theme")
                                                    }
                                                }
                                            }
                                        }
                                        Text {
                                            width: parent.width
                                            visible: pageColors.cc.themeTransfer && pageColors.cc.settingsStatus !== ""
                                            text: pageColors.cc.settingsStatus
                                            color: pageColors.cc.settingsStatusOk ? pageColors.cc.labelInk : Theme.red
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round(11 * FontConfig.scale)
                                            wrapMode: Text.WrapAnywhere
                                        }

                                        Rectangle {
                                            width: parent.width
                                            height: 32
                                            radius: 8
                                            visible: pageColors.cc.themeApplyBusy || pageColors.cc.themeApplyStatus !== "" || pageColors.cc.themeApplyMessage !== ""
                                            color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
                                            border.color: pageColors.cc.themeApplyBusy ? Theme.accent : (pageColors.cc.themeApplyStatus === "error" ? Theme.red : Theme.green)
                                            border.width: 1

                                            Row {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                spacing: 8
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: pageColors.cc.themeApplyBusy ? "󰑓" : (pageColors.cc.themeApplyStatus === "error" ? "󰅚" : "󰄬")
                                                    color: pageColors.cc.themeApplyBusy ? Theme.accent : (pageColors.cc.themeApplyStatus === "error" ? Theme.red : Theme.green)
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale)}
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - 24
                                                    text: pageColors.cc.themeApplyMessage !== "" ? pageColors.cc.themeApplyMessage : (pageColors.cc.themeApplyBusy ? I18n.t("Применение темы...", "Applying theme…") : I18n.t("Тема применена", "Theme applied"))
                                                    color: pageColors.cc.labelInk
                                                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: I18n.t("В тему входят палитра, стиль стекла, шрифт и его размер. Обои останутся прежними.", "Themes include colors, glass settings, font and size. Your wallpaper stays unchanged.")
                                            color: pageColors.cc.detailInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Text { text: I18n.t("Стиль интерфейса", "Interface style"); color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }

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
                                            keyboardFocused: pageColors.cc.navZone === "content" && pageColors.cc.currentPage === "colors" && pageColors.cc.contentFocusIndex === (modelData.id === "glass" ? 0 : (modelData.id === "classic" ? 1 : 2))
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
                                    keyboardFocused: pageColors.cc.navZone === "content" && pageColors.cc.contentFocusIndex === 3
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
                                        color: pageColors.cc.groupFill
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
                                                    id: sliderLabel
                                                    width: Math.min(gs.width * 0.4, Math.round(110 * Math.max(1, FontConfig.scale)))
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: gs.label
                                                    color: pageColors.cc.detailInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((11) * FontConfig.scale)
                                                    elide: Text.ElideRight
                                                }
                                                Item {
                                                    id: track
                                                    width: Math.max(1, gs.width - sliderLabel.width - 44 - 2 * gs.spacing)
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
                                                    color: pageColors.cc.labelInk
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
                                                        id: presetTile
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
                                                            text: presetTile.modelData.label
                                                            wrapMode: Text.Wrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
                                                            color: presetTile.active ? Theme.accentInk : pageColors.cc.labelInk
                                                            font.family: FontConfig.family
                                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                                            font.bold: presetTile.active
                                                        }

                                                        MouseArea {
                                                            id: gpMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: Theme.applyGlassPreset(presetTile.modelData.id)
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
                                                color: pageColors.cc.detailInk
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
                                                        id: optionTile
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
                                                            text: optionTile.modelData.label + ": " + (optionTile.enabledFlag ? I18n.t("вкл", "on") : I18n.t("выкл", "off"))
                                                            wrapMode: Text.Wrap
                                                            maximumLineCount: 2
                                                            elide: Text.ElideRight
                                                            color: optionTile.enabledFlag ? Theme.accentInk : pageColors.cc.labelInk
                                                            font.family: FontConfig.family
                                                            font.pixelSize: Math.round((10) * FontConfig.scale)}

                                                        MouseArea {
                                                            id: toggleMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                if (optionTile.modelData.id === "adaptive") Theme.setGlassAdaptive(!Theme.glassAdaptive)
                                                                else Theme.setGlassBlur(!Theme.glassBlur)
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Text { text: I18n.t("Matugen (автоподбор цветов)", "Matugen (automatic colors)"); color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }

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
                                        model: pageColors.cc.colorPresetsByMode("dynamic")
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            id: dynamicTile
                                            required property int index
                                            readonly property alias modeButton: modeToggle
                                            signal clicked()
                                            onClicked: pageColors.cc.applyColorPreset(modelData)
                                            Layout.preferredWidth: dynamicGrid.tileWidth
                                            Layout.preferredHeight: dynamicGrid.tileHeight
                                            width: dynamicGrid.tileWidth
                                            height: dynamicGrid.tileHeight
                                            radius: 14
                                            property bool kbdFocused: pageColors.cc.navZone === "content" && pageColors.cc.currentPage === "colors" && pageColors.cc.contentFocusIndex === 4 + 2 * dynamicTile.index
                                            color: (pageColors.cc.activeColorPreset === modelData.id || dynMouse.containsMouse) ? Theme.emphasis(pageColors.cc.activeColorPreset === modelData.id, false, dynMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (pageColors.cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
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
                                                    color: pageColors.cc.activeColorPreset === dynamicTile.modelData.id ? Theme.accentInk : Theme.accent
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((18) * FontConfig.scale)}

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: dynamicTile.modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === dynamicTile.modelData.id ? Theme.accentInk : pageColors.cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: pageColors.cc.activeColorPreset === dynamicTile.modelData.id && Theme.matugenColors.sourceColor
                                                            ? "Matugen Fidelity · " + Theme.matugenColors.sourceColor.toUpperCase()
                                                            : "Waypaper · Matugen Fidelity"
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === dynamicTile.modelData.id ? Theme.accentInk : pageColors.cc.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                }

                                                Rectangle {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    id: modeToggle
                                                    signal clicked()
                                                    onClicked: {
                                                        if (pageColors.cc.themeApplyBusy || pageColors.cc.settingsBusy) return
                                                        pageColors.cc.wallpaperColorMode = pageColors.cc.wallpaperColorMode === "dark" ? "light" : "dark"
                                                        pageColors.cc.saveColorPresets()
                                                        if (pageColors.cc.activeColorPreset === dynamicTile.modelData.id) pageColors.cc.applyColorPreset(dynamicTile.modelData)
                                                    }
                                                    implicitWidth: Math.max(52, Math.ceil(48 * FontConfig.scale))
                                                    implicitHeight: Math.max(24, Math.ceil(20 * FontConfig.scale))
                                                    radius: 12
                                                    property bool kbdFocused: pageColors.cc.navZone === "content" && pageColors.cc.currentPage === "colors" && pageColors.cc.contentFocusIndex === 5 + 2 * dynamicTile.index
                                                    color: pageColors.cc.wallpaperColorMode === "dark" ? (pageColors.cc.activeColorPreset === dynamicTile.modelData.id ? Theme.bg : Theme.chipFill) : Theme.yellow
                                                    border.color: kbdFocused ? Theme.accent : Theme.chipFillHover
                                                    border.width: kbdFocused ? 2 : 1
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: pageColors.cc.wallpaperColorMode === "dark" ? I18n.dark : I18n.light
                                                        color: pageColors.cc.activeColorPreset === dynamicTile.modelData.id && pageColors.cc.wallpaperColorMode === "dark" ? pageColors.cc.labelInk : (pageColors.cc.wallpaperColorMode === "light" ? Theme.bg : pageColors.cc.labelInk)
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: modeToggle.clicked()
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: dynMouse
                                                anchors.fill: parent
                                                z: -1
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: dynamicTile.clicked()
                                            }
                                        }
                                    }
                                }

                                Row {
                                    spacing: 8
                                    Text { text: "󰖔"; color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                    Text { text: I18n.t("Тёмные темы", "Dark themes"); color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }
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
                                        model: pageColors.cc.colorPresetsByMode("dark")
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            id: darkTile
                                            signal clicked()
                                            onClicked: pageColors.cc.applyColorPreset(modelData)
                                            Layout.preferredWidth: darkGrid.tileWidth
                                            Layout.preferredHeight: darkGrid.tileHeight
                                            width: darkGrid.tileWidth
                                            height: darkGrid.tileHeight
                                            radius: 14
                                            property bool kbdFocused: pageColors.cc.navZone === "content" && pageColors.cc.currentPage === "colors" && pageColors.cc.contentFocusIndex === index + pageColors.presetStart
                                            color: (pageColors.cc.activeColorPreset === modelData.id || cpdMouse.containsMouse) ? Theme.emphasis(pageColors.cc.activeColorPreset === modelData.id, false, cpdMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (pageColors.cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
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
                                                        model: pageColors.cc.presetSwatches(darkTile.modelData)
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
                                                        text: darkTile.modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === darkTile.modelData.id ? Theme.accentInk : pageColors.cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: I18n.t("Тёмная · ", "Dark · ") + pageColors.cc.presetSwatches(darkTile.modelData).join(" ")
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === darkTile.modelData.id ? Theme.accentInk : pageColors.cc.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    visible: pageColors.cc.activeColorPreset === darkTile.modelData.id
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
                                                onClicked: darkTile.clicked()
                                            }
                                        }
                                    }
                                }

                                Row {
                                    spacing: 8
                                    Text { text: "󰖨"; color: Theme.yellow; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                    Text { text: I18n.t("Светлые темы", "Light themes"); color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }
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
                                        model: pageColors.cc.colorPresetsByMode("light")
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            id: lightTile
                                            signal clicked()
                                            onClicked: pageColors.cc.applyColorPreset(modelData)
                                            Layout.preferredWidth: lightGrid.tileWidth
                                            Layout.preferredHeight: lightGrid.tileHeight
                                            width: lightGrid.tileWidth
                                            height: lightGrid.tileHeight
                                            radius: 14
                                            property int kbdOffset: pageColors.presetStart + darkGrid.count
                                            property bool kbdFocused: pageColors.cc.navZone === "content" && pageColors.cc.currentPage === "colors" && pageColors.cc.contentFocusIndex === index + kbdOffset
                                            color: (pageColors.cc.activeColorPreset === modelData.id || cplMouse.containsMouse) ? Theme.emphasis(pageColors.cc.activeColorPreset === modelData.id, false, cplMouse.containsMouse) : Theme.chipFillHover
                                            border.color: kbdFocused ? Theme.accent2 : (pageColors.cc.activeColorPreset === modelData.id ? Theme.accent : Theme.chipFillHover)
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
                                                        model: pageColors.cc.presetSwatches(lightTile.modelData)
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
                                                        text: lightTile.modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === lightTile.modelData.id ? Theme.accentInk : pageColors.cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: I18n.t("Светлая · ", "Light · ") + pageColors.cc.presetSwatches(lightTile.modelData).join(" ")
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === lightTile.modelData.id ? Theme.accentInk : pageColors.cc.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    visible: pageColors.cc.activeColorPreset === lightTile.modelData.id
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
                                                onClicked: lightTile.clicked()
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    width: parent.width
                                    radius: 10
                                    color: pageColors.cc.groupFill
                                    implicitHeight: noteCol.implicitHeight + 16

                                    Column {
                                        id: noteCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 4

                                        Text {
                                            width: parent.width
                                            text: I18n.t("Стиль сохраняется в ui-style.json в XDG config. «Автоподбор цветов» берёт палитру из waypaper (matugen image, dark/light).", "Style is saved in ui-style.json in XDG config. Automatic colors use the Waypaper palette via Matugen.")
                                            color: pageColors.cc.detailInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }
                        }
