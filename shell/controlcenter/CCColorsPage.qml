pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageColors
    property var cc: null

    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageColors
        groups: [styleGrid, [motionLink], [colorModeTile], dynamicGrid, presetGrid]
    }
    readonly property int presetStart: styleGrid.count + 2 + dynamicGrid.count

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
                                            height: Math.round(32 * FontConfig.scale)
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

                                Text { text: I18n.t("Стиль панелей", "Panel style"); color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }

                                Item {
                                    width: parent.width
                                    height: styleGrid.implicitHeight

                                    CCTileGrid {
                                        id: styleGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: Math.round(122 * FontConfig.scale)
                                        maxTileWidth: Math.round(220 * FontConfig.scale)
                                        maxColumns: 3
                                        tileHeight: Math.ceil(92 * FontConfig.scale)
                                        spacing: 10
                                        model: [
                                            { id: "glass", icon: "󰂵" },
                                            { id: "classic", icon: "󰘔" },
                                            { id: "material", icon: "󰸉" }
                                        ]
                                        tileDelegate: CCAction {
                                            id: parentTile
                                            kind: CCAction.Preview
                                            required property var modelData
                                            Layout.preferredWidth: styleGrid.tileWidth
                                            Layout.preferredHeight: styleGrid.tileHeight
                                            width: styleGrid.tileWidth
                                            height: styleGrid.tileHeight
                                            keyboardFocused: pageColors.cc.navZone === "content" && pageColors.cc.currentPage === "colors" && pageColors.cc.contentFocusIndex === (modelData.id === "glass" ? 0 : (modelData.id === "classic" ? 1 : 2))
                                            active: Theme.renderStyle === modelData.id
                                            subtext: AutomationService.style === modelData.id ? I18n.t("По сценарию", "Shell scenario") : ""
                                            inlineContent: false
                                            iconPixelSize: 16
                                            iconDelegate: CCStylePreview { styleId: parentTile.modelData.id }
                                            text: modelData.id === "glass" ? I18n.t("Стекло", "Glass") : (modelData.id === "classic" ? I18n.t("Классика", "Classic") : "Material UI")
                                            onClicked: Theme.setUiStyle(modelData.id)
                                        }
                                    }
                                }

                                CCSearchResult {
                                    id: motionLink
                                    objectName: "colors-animation-settings"
                                    width: parent.width
                                    height: implicitHeight
                                    title: I18n.t("Анимации интерфейса  ›", "Interface animations  ›")
                                    detail: I18n.t("Скорость, характер движения и предпросмотр", "Speed, motion profile and live preview")
                                    selected: pageColors.gridNavigation.focused && !pageColors.cc.searchFocused && pageColors.cc.contentFocusIndex === styleGrid.count
                                    function activate() { pageColors.cc.selectPage("animations") }
                                    onActivated: activate()
                                }

                                CCSwitch {
                                    id: colorModeTile
                                    width: Math.min(parent.width, Math.round(340 * FontConfig.scale))
                                    text: I18n.t("Режим оформления: ", "Color mode: ")
                                        + (pageColors.cc.displayColorMode === "light" ? I18n.light : I18n.dark)
                                    checked: pageColors.cc.displayColorMode === "light"
                                    enabled: !pageColors.cc.themeApplyBusy && !pageColors.cc.settingsBusy
                                    keyboardFocused: pageColors.cc.navZone === "content" && pageColors.cc.contentFocusIndex === styleGrid.count + 1
                                    onToggled: pageColors.cc.setColorMode(checked ? "light" : "dark")
                                }

                                Text { text: I18n.t("Цвета из обоев", "Wallpaper colors"); color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }

                                Item {
                                    width: parent.width
                                    height: dynamicGrid.implicitHeight

                                    CCTileGrid {
                                        id: dynamicGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: Math.round(200 * FontConfig.scale)
                                        maxTileWidth: Math.round(370 * FontConfig.scale)
                                        maxColumns: 1
                                        tileHeight: Math.max(64, Math.round(54 * FontConfig.scale))
                                        model: pageColors.cc.colorPresets.filter(p => p.kind === "wallpaper")
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            id: dynamicTile
                                            required property int index
                                            signal clicked()
                                            onClicked: pageColors.cc.applyColorPreset(modelData)
                                            Layout.preferredWidth: dynamicGrid.tileWidth
                                            Layout.preferredHeight: dynamicGrid.tileHeight
                                            width: dynamicGrid.tileWidth
                                            height: dynamicGrid.tileHeight
                                            radius: 14
                                            property bool kbdFocused: pageColors.cc.navZone === "content" && pageColors.cc.currentPage === "colors" && pageColors.cc.contentFocusIndex === pageColors.presetStart - dynamicGrid.count + dynamicTile.index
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
                                                            : "Live wallpaper · Matugen Fidelity"
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === dynamicTile.modelData.id ? Theme.accentInk : pageColors.cc.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    visible: pageColors.cc.activeColorPreset === dynamicTile.modelData.id
                                                    text: "󰄬"
                                                    color: Theme.accentInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round(12 * FontConfig.scale)
                                                }
                                            }

                                            MouseArea {
                                                id: dynMouse
                                                anchors.fill: parent
                                                enabled: !pageColors.cc.themeApplyBusy && !pageColors.cc.settingsBusy
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: dynamicTile.clicked()
                                            }
                                        }
                                    }
                                }

                                Row {
                                    spacing: 8
                                    Text { text: "󰏘"; color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                                    Text { text: I18n.t("Цветовые схемы", "Color schemes"); color: pageColors.cc.labelInk; font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true }
                                }

                                Item {
                                    width: parent.width
                                    height: presetGrid.implicitHeight

                                    CCTileGrid {
                                        id: presetGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: Math.round(188 * FontConfig.scale)
                                        maxTileWidth: Math.round(290 * FontConfig.scale)
                                        tileHeight: Math.max(54, Math.ceil(53 * FontConfig.scale))
                                        model: pageColors.cc.colorPresets.filter(p => p.kind !== "wallpaper")
                                        tileDelegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            id: schemeTile
                                            Accessible.name: modelData.name + " · " + pageColors.cc.presetSwatches(modelData).join(" ")
                                            Accessible.role: Accessible.RadioButton
                                            Accessible.checked: pageColors.cc.activeColorPreset === modelData.id
                                            signal clicked()
                                            onClicked: pageColors.cc.applyColorPreset(modelData)
                                            Layout.preferredWidth: presetGrid.tileWidth
                                            Layout.preferredHeight: presetGrid.tileHeight
                                            width: presetGrid.tileWidth
                                            height: presetGrid.tileHeight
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
                                                        model: pageColors.cc.presetSwatches(schemeTile.modelData)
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
                                                        text: schemeTile.modelData.name
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === schemeTile.modelData.id ? Theme.accentInk : pageColors.cc.labelInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                                        font.bold: true
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        text: pageColors.cc.activeColorPreset === schemeTile.modelData.id ? I18n.t("Выбрано", "Selected") : ""
                                                        visible: text !== ""
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
                                                        color: pageColors.cc.activeColorPreset === schemeTile.modelData.id ? Theme.accentInk : pageColors.cc.detailInk
                                                        font.family: FontConfig.family
                                                        font.pixelSize: Math.round((10) * FontConfig.scale)}
                                                }

                                                Text {
                                                    Layout.alignment: Qt.AlignVCenter
                                                    visible: pageColors.cc.activeColorPreset === schemeTile.modelData.id
                                                    text: "󰄬"
                                                    color: Theme.accentInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((12) * FontConfig.scale)}
                                            }

                                            MouseArea {
                                                id: cpdMouse
                                                anchors.fill: parent
                                                enabled: !pageColors.cc.themeApplyBusy && !pageColors.cc.settingsBusy
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: schemeTile.clicked()
                                            }
                                        }
                                    }
                                }

                                Column {
                                    width: parent.width
                                    spacing: 8
                                    visible: Theme.renderStyle === "glass"
                                    opacity: visible ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }

                                    Text {
                                        width: parent.width
                                        text: I18n.t("Настройка стекла", "Glass appearance")
                                        color: pageColors.cc.labelInk
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round(14 * FontConfig.scale)
                                        font.bold: true
                                    }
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
                                                height: Math.max(Math.round(30 * FontConfig.scale), sliderLabel.implicitHeight)
                                                spacing: 8
                                                Text {
                                                    id: sliderLabel
                                                    width: Math.min(gs.width * 0.4, Math.round(110 * Math.max(1, FontConfig.scale)))
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: gs.label
                                                    color: pageColors.cc.detailInk
                                                    font.family: FontConfig.family
                                                    font.pixelSize: Math.round((11) * FontConfig.scale)
                                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                }
                                                Item {
                                                    id: track
                                                    width: Math.max(1, gs.width - sliderLabel.width - Math.round(44 * FontConfig.scale) - 2 * gs.spacing)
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
                                                    width: Math.round(44 * FontConfig.scale)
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
                                                    minTileWidth: Math.round(85 * FontConfig.scale)
                                                    maxTileWidth: Math.round(140 * FontConfig.scale)
                                                    tileHeight: Math.round(38 * FontConfig.scale)
                                                    model: [
                                                        { id: "light", label: I18n.t("Прозрачное", "Clear") },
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
                                                            && (modelData.id === "light" ? !Theme.glassAdaptive : Theme.glassAdaptive)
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

                                            GlassSlider {
                                                label: Theme.glassAdaptive ? I18n.t("Плотность", "Density") : I18n.t("Непрозрачность", "Film opacity")
                                                value: Theme.glassAdaptive ? Theme.glassOpacity : Theme.glassManualCoverage
                                                minVal: Theme.glassAdaptive ? 0.5 : 0.10
                                                maxVal: 1.0
                                                onMoved: (v) => Theme.glassAdaptive ? Theme.setGlassOpacity(v) : Theme.setGlassManualCoverage(v)
                                            }
                                            GlassSlider { label: I18n.t("Блики", "Highlights"); value: Theme.glassHighlightStrength; minVal: 0.0; maxVal: 1.0; onMoved: (v) => Theme.setGlassHighlightStrength(v) }
                                            GlassSlider { label: I18n.t("Кромка", "Rim"); value: Theme.glassBorderStrength; minVal: 0.0; maxVal: 1.0; onMoved: (v) => Theme.setGlassBorderStrength(v) }

                                            Text {
                                                width: parent.width
                                                text: Theme.glassAdaptive
                                                    ? I18n.t("Автоконтраст сохраняет читаемость. Выбери «Прозрачное», чтобы вручную задать лёгкую плёнку.",
                                                        "Auto contrast protects text. Choose Clear to set a lighter film manually.")
                                                    : I18n.t("Ручная плёнка: низкое значение открывает фон. Контролы сохраняют подложки; текст без подложки зависит от фона. Размытие и преломление задаёт композитор.",
                                                        "Manual film: lower values reveal the background. Controls retain their backing; unbacked text depends on the backdrop. Blur and refraction are compositor effects.")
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
                                                    minTileWidth: Math.round(125 * FontConfig.scale)
                                                    maxTileWidth: Math.round(190 * FontConfig.scale)
                                                    tileHeight: Math.round(38 * FontConfig.scale)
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
                                            text: I18n.t("Сохранение и перенос темы", "Save and transfer theme")
                                            color: pageColors.cc.labelInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((13) * FontConfig.scale)
                                            font.bold: true
                                        }

                                        Row {
                                            spacing: 4
                                            width: parent.width

                                            Repeater {
                                                model: ["bg", "surface", "surface1", "overlay", "fg", "accent", "accent2", "green", "yellow", "orange", "red", "mauve"]

                                                delegate: Rectangle {
                                                    required property var modelData
                                                    width: Math.min(24, Math.max(1, (curSchemeCol.width - 44) / 12))
                                                    height: Math.max(16, Math.round(18 * FontConfig.scale))
                                                    radius: 6
                                                    color: Theme[modelData]
                                                    border.color: Theme.overlay
                                                    border.width: 1
                                                }
                                            }
                                        }

                                        GridLayout {
                                            width: Math.min(parent.width, columns * Math.round(172 * FontConfig.scale) + (columns - 1) * columnSpacing)
                                            columns: parent.width >= Math.round(260 * FontConfig.scale) ? 2 : 1
                                            columnSpacing: 8
                                            rowSpacing: 6
                                            Repeater {
                                                model: [I18n.t("Экспорт темы", "Export theme"), I18n.t("Импорт темы", "Import theme")]
                                                delegate: Rectangle {
                                                    required property int index
                                                    id: transferButton
                                                    required property string modelData
                                                    Layout.fillWidth: true
                                                    Layout.minimumWidth: 0
                                                    Layout.preferredWidth: 1
                                                    implicitHeight: Math.max(38, Math.round(34 * FontConfig.scale))
                                                    radius: 10
                                                    enabled: !pageColors.cc.settingsBusy && !pageColors.cc.themeApplyBusy
                                                    Accessible.role: Accessible.Button
                                                    Accessible.name: modelData
                                                    Accessible.onPressAction: transferButton.activate()
                                                    function activate() {
                                                        if (!enabled) return
                                                        if (index === 0) pageColors.cc.exportSettings(true)
                                                        else pageColors.cc.openSettingsDialog("import-theme")
                                                    }
                                                    opacity: enabled ? 1 : 0.6
                                                    color: actionMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                                                    border.color: actionMouse.containsMouse ? Theme.accent : Theme.glassBorder
                                                    Text {
                                                        anchors.fill: parent
                                                        anchors.margins: 4
                                                        horizontalAlignment: Text.AlignHCenter
                                                        verticalAlignment: Text.AlignVCenter
                                                        wrapMode: Text.Wrap
                                                        maximumLineCount: 2
                                                        elide: Text.ElideRight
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
                                                        onClicked: transferButton.activate()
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

                                        Text {
                                            width: parent.width
                                            text: I18n.t("Экспорт сохраняет стиль, палитру и шрифт, без обоев.", "Export saves the style, palette and font, without wallpaper.")
                                            color: pageColors.cc.detailInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((10) * FontConfig.scale)
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                            }
                        }
