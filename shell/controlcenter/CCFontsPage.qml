pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageFonts
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageFonts
        groups: [fontGrid, sizeGrid, resetGrid]
    }
    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: fontsCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: fontsCol
        width: parent.width
        spacing: 12
        bottomPadding: 16

        Text {
            text: I18n.t("Предпросмотр шрифта", "Font preview")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        // Живой предпросмотр выбранного шрифта.
        Rectangle {
            width: parent.width
            radius: CCDesign.groupRadius
            color: Theme.glassEnabled ? Theme.chipFill : Theme.bg
            border.color: Theme.chipFillHover
            border.width: 1
            implicitHeight: previewCol.implicitHeight + 20

            Column {
                id: previewCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 12
                spacing: 6

                Row {
                    width: parent.width
                    spacing: 10
                    Text {
                        id: previewIcon
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰛖"
                        color: Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((20) * FontConfig.scale)}
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - previewIcon.width - parent.spacing)
                        text: I18n.t("Aa Бб 0123", "Aa Bb 0123")
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((22) * FontConfig.scale)
                        font.bold: true
                    }
                }

                Text {
                    width: parent.width
                    text: I18n.t("Съешь ещё этих мягких французских булок, да выпей чаю.", "The quick brown fox jumps over the lazy dog.")
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((12) * FontConfig.scale)
                    wrapMode: Text.WordWrap
                }

                Text {
                    width: parent.width
                    text: I18n.t("Иконки: 󰕾 󰖩 󰍛 󰐥 󰅒 󰏘 󰥔 󰝰", "Icons: 󰕾 󰖩 󰍛 󰐥 󰅒 󰏘 󰥔 󰝰")
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((14) * FontConfig.scale)}

                Text {
                    width: parent.width
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((10) * FontConfig.scale)
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    text: {
                        var m = FontConfig.metaFor(FontConfig.family)
                        return I18n.t("Активно: ", "Active: ") + (m ? m.label : FontConfig.family)
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

        Text {
            text: I18n.t("Доступные шрифты", "Available fonts")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)
            font.bold: true
        }

        Text {
            width: parent.width
            text: I18n.t("Изменения сразу видны по всей оболочке. Все шрифты поддерживают иконки.", "Changes apply immediately across the shell. All fonts support icons.")
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)
            wrapMode: Text.WordWrap
        }

        Item {
            width: parent.width
            height: fontGrid.implicitHeight

            CCTileGrid {
                id: fontGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.max(150, Math.ceil(155 * FontConfig.scale))
                maxTileWidth: Math.round(245 * FontConfig.scale)
                tileHeight: Math.max(96, Math.ceil(88 * FontConfig.scale))
                model: FontConfig.availableFonts
                tileDelegate: Rectangle {
                    id: fontTile
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: fontGrid.tileWidth
                    Layout.preferredHeight: fontGrid.tileHeight
                    width: fontGrid.tileWidth
                    height: fontGrid.tileHeight
                    radius: CCDesign.rowRadius
                    property bool kbdFocused: pageFonts.cc.navZone === "content" && pageFonts.cc.currentPage === "fonts" && pageFonts.cc.contentFocusIndex === index
                    readonly property bool hovered: fontMouse.containsMouse
                    property bool active: FontConfig.family === modelData.family
                    readonly property color ink: Theme.tileInk(active, hovered, false, color)
                    signal clicked()
                    onClicked: FontConfig.setFamily(modelData.family)
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.label
                    Accessible.checkable: true
                    Accessible.checked: active
                    Accessible.onPressAction: fontTile.clicked()
                    color: Theme.tileFill(active, hovered)
                    border.color: kbdFocused ? (active ? ink : Theme.accent) : (active ? Theme.accent : Theme.chipFillHover)
                    border.width: kbdFocused ? 2 : 1
                    Behavior on color { enabled: !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        spacing: 3

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: Math.round(14 * FontConfig.scale)
                            text: "Aa 0123 󰕾"
                            color: fontTile.ink
                            font.family: fontTile.modelData.family
                            font.pixelSize: Math.round((22) * FontConfig.scale)}

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: fontTile.modelData.label
                            color: fontTile.ink
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((11) * FontConfig.scale)
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: fontTile.modelData.note
                            color: Theme.tileInk(fontTile.active, fontTile.hovered, true, fontTile.color)
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((9) * FontConfig.scale)
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 6
                        anchors.rightMargin: 8
                        text: fontTile.active ? "󰄬" : ""
                        color: fontTile.ink
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((13) * FontConfig.scale)}

                    MouseArea {
                        id: fontMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: fontTile.clicked()
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

        Row {
            width: parent.width
            spacing: 8
            Text {
                text: I18n.t("Размер шрифта", "Font size")
                color: Theme.fg
                font.family: FontConfig.family
                font.pixelSize: Math.round((14) * FontConfig.scale)
                font.bold: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(FontConfig.scale * 100) + "%"
                color: Theme.accent
                font.family: FontConfig.family
                font.pixelSize: Math.round((12) * FontConfig.scale)
                font.bold: true
            }
        }

        Item {
            width: parent.width
            height: sizeGrid.implicitHeight

            CCChoiceGrid {
                id: sizeGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.round(64 * FontConfig.scale)
                maxTileWidth: Math.round(96 * FontConfig.scale)
                tileHeight: Math.max(38, Math.round(34 * FontConfig.scale))
                model: FontConfig.scalePresets
                tileDelegate: CCAction {
                    kind: CCAction.Choice
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: sizeGrid.tileWidth
                    Layout.preferredHeight: sizeGrid.tileHeight
                    width: sizeGrid.tileWidth
                    height: sizeGrid.tileHeight
                    keyboardFocused: pageFonts.gridNavigation.focused && pageFonts.cc.contentFocusIndex === fontGrid.count + index
                    active: Math.abs(FontConfig.scale - modelData) < 0.001
                    text: Math.round(modelData * 100) + "%"
                    onClicked: FontConfig.setScale(modelData)
                }
            }
        }

        // Тонкая подстройка масштаба — свой ползунок в стиле темы.
        Item {
            id: sizeSlider
            width: parent.width
            height: 36
            readonly property real frac: (FontConfig.scale - FontConfig.minScale)
                / (FontConfig.maxScale - FontConfig.minScale)

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: Theme.materialActive ? 12 : CCDesign.compact ? 5 : 8
                radius: height / 2
                color: Theme.chipFillHover

                Rectangle {
                    width: parent.width * sizeSlider.frac
                    height: parent.height
                    radius: parent.radius
                    color: Theme.accent
                }
            }

            Rectangle {
                width: 18; height: 18; radius: 9
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(sizeSlider.width - width,
                    sizeSlider.frac * sizeSlider.width - width / 2))
                color: Theme.fg
                border.color: Theme.accent
                border.width: 2
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function applyFrom(x) {
                    var f = Math.max(0, Math.min(1, x / sizeSlider.width))
                    FontConfig.setScaleDuringDrag(FontConfig.minScale + f * (FontConfig.maxScale - FontConfig.minScale))
                }
                // Preview continuously, persist the final scale once per gesture.
                onPressed: (mouse) => applyFrom(mouse.x)
                onReleased: FontConfig.save()
                onCanceled: FontConfig.save()
                onPositionChanged: (mouse) => { if (pressed) applyFrom(mouse.x) }
            }
            CCWheel {
                current: FontConfig.scale
                minimum: FontConfig.minScale
                maximum: FontConfig.maxScale
                step: 0.05
                onAdjusted: nextValue => FontConfig.setScale(Math.round(nextValue * 100) / 100)
            }
        }

        Item {
            width: parent.width
            height: resetGrid.implicitHeight

            CCTileGrid {
                id: resetGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.round(180 * FontConfig.scale)
                maxTileWidth: Math.round(284 * FontConfig.scale)
                tileHeight: Math.max(52, Math.round(50 * FontConfig.scale))
                maxColumns: 3
                model: ["reset"]
                tileDelegate: CCAction {
                    kind: CCAction.Link
                    required property var modelData
                    Layout.preferredWidth: resetGrid.tileWidth
                    Layout.preferredHeight: resetGrid.tileHeight
                    width: resetGrid.tileWidth
                    height: resetGrid.tileHeight
                    keyboardFocused: pageFonts.cc.navZone === "content" && pageFonts.cc.currentPage === "fonts" && pageFonts.cc.contentFocusIndex === FontConfig.availableFonts.length + FontConfig.scalePresets.length
                    active: FontConfig.family === FontConfig.defaultFamily && FontConfig.scale === 1
                    inlineContent: true
                    iconPixelSize: 16
                    subtextMaximumLineCount: 2
                    icon: "󰑓"
                    text: I18n.t("Сбросить шрифт", "Reset font")
                    subtext: I18n.t("вернуть JetBrains Mono", "restore JetBrains Mono")
                    onClicked: FontConfig.reset()
                }
            }
        }
    }
}
