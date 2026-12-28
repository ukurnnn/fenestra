pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

Flickable {
    id: dockPage
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: dockPage
        groups: [[dockSwitch], [sizeCard], positionGrid, [zoomSwitch], zoomSettings, outputChooser.targets, outputChooser.options].concat(apps.navigationGroups)
    }

    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: dockCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: dockCol
        width: parent.width
        spacing: 14

        CCSwitch {
            id: dockSwitch
            width: parent.width
            text: I18n.t("Показывать док у края экрана", "Show dock at screen edge")
            checked: DockConfig.effectiveEnabled
            keyboardFocused: dockPage.cc?.navZone === "content" && dockPage.cc.contentFocusIndex === 0
            onToggled: DockConfig.setEnabled(checked)
            function activate() { DockConfig.setEnabled(!DockConfig.effectiveEnabled) }
        }

        Text {
            text: I18n.t("Размер дока", "Dock size") + (dockPage.gridNavigation.focused && dockPage.cc.contentFocusIndex === 1 ? "   − / +" : "")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((12) * FontConfig.scale)
            font.bold: true
        }

        Rectangle {
            id: sizeCard
            function adjustStep(direction) {
                DockConfig.setIconSize(DockConfig.effectiveIconSize + direction * sizeSlider.stepSize)
            }
            function activate() {
                const sizes = [28, 36, 44]
                DockConfig.setIconSize(sizes[(sizes.indexOf(DockConfig.effectiveIconSize) + 1) % sizes.length])
            }
            width: parent.width
            height: sizeSlider.implicitHeight + 16
            radius: CCDesign.rowRadius
            color: Theme.chipFill
            border.color: dockPage.cc && dockPage.cc.navZone === "content" && dockPage.cc.currentPage === "dock" && dockPage.cc.contentFocusIndex === 1 ? Theme.accent2 : Theme.chipFillHover
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: DockConfig.effectiveIconSize + " px"
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((11) * FontConfig.scale)}

                CCSlider {
                    id: sizeSlider
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - 80 * FontConfig.scale)
                    Accessible.name: I18n.t("Размер дока", "Dock size")
                    from: 24
                    to: 56
                    stepSize: 2
                    value: DockConfig.effectiveIconSize
                    onStepped: nextValue => DockConfig.setIconSize(nextValue)
                    onMoved: DockConfig.setIconSize(Math.round(value))
                    onPressedChanged: {
                        if (pressed && dockPage.cc) {
                            dockPage.cc.selectPage("dock")
                            dockPage.cc.contentFocusIndex = 1
                            dockPage.cc.navZone = "content"
                        }
                    }
                }
            }
        }

        Text {
            text: I18n.t("Положение", "Position")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((12) * FontConfig.scale)
            font.bold: true
        }

        Item {
            width: parent.width
            height: positionGrid.implicitHeight

            CCTileGrid {
                id: positionGrid
                anchors.top: parent.top
                width: parent.width
                minTileWidth: Math.round(100 * FontConfig.scale)
                maxTileWidth: Math.round(155 * FontConfig.scale)
                maxColumns: width >= 4 * minTileWidth + 3 * spacing ? 4 : 2
                tileHeight: Math.round(58 * FontConfig.scale)
                model: [
                    { id: "bottom", label: I18n.t("Внизу", "Bottom"), icon: "󰅀" },
                    { id: "left", label: I18n.t("Слева", "Left"), icon: "󰅁" },
                    { id: "right", label: I18n.t("Справа", "Right"), icon: "󰅂" },
                    { id: "top", label: I18n.t("Сверху", "Top"), icon: "󰅃" }
                ]
                tileDelegate: CCAction {
                    kind: CCAction.Preview
                    required property var modelData
                    required property int index
                    Layout.preferredWidth: positionGrid.tileWidth
                    Layout.preferredHeight: positionGrid.tileHeight
                    width: positionGrid.tileWidth
                    height: positionGrid.tileHeight
                    active: DockConfig.effectivePosition === modelData.id
                    keyboardFocused: dockPage.cc && dockPage.cc.navZone === "content"
                                     && dockPage.cc.currentPage === "dock"
                                     && dockPage.cc.contentFocusIndex === 2 + index
                    id: dockEdge
                    iconDelegate: CCScreenEdgeIcon {
                        edge: dockEdge.modelData.id
                        ink: dockEdge.ink
                        sizeScale: FontConfig.scale
                        dock: true
                    }
                    text: modelData.label
                    onClicked: DockConfig.setPosition(modelData.id)
                }
            }
        }

        CCSwitch {
            id: zoomSwitch
            width: parent.width
            text: Theme.motionEnabled ? I18n.t("Увеличение при наведении", "Magnify on hover")
                : I18n.t("Увеличение · анимации отключены", "Magnification · motion disabled")
            checked: DockConfig.magnification
            keyboardFocused: dockPage.gridNavigation.focused && dockPage.cc.contentFocusIndex === 6
            onToggled: DockConfig.setZoom("magnification", checked)
            function activate() { DockConfig.setZoom("magnification", !DockConfig.magnification) }
        }
        Repeater {
            id: zoomSettings
            model: DockConfig.magnification ? [
                {key:"zoomPercent", label:I18n.t("Увеличение", "Magnification"), min:10, max:100, step:5},
                {key:"zoomRadius", label:I18n.t("Радиус в ячейках", "Radius in cells"), min:2, max:5, step:1},
                {key:"zoomSpeed", label:I18n.t("Скорость", "Speed"), min:50, max:200, step:10}
            ] : []
            delegate: RowLayout {
                id: setting
                required property var modelData
                required property int index
                width: dockCol.width
                function adjustStep(direction) { DockConfig.setZoom(modelData.key, slider.value + direction * modelData.step) }
                function activate() { adjustStep(slider.value >= slider.to ? (slider.from-slider.to)/slider.stepSize : 1) }
                Text {
                    Layout.preferredWidth: setting.width * 0.48
                    text: setting.modelData.label + " · " + DockConfig[setting.modelData.key] + (setting.index === 1 ? "" : "%")
                    wrapMode: Text.Wrap
                    color: dockPage.gridNavigation.isFocused(zoomSettings, setting.index) ? Theme.accent : Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(12 * FontConfig.scale)
                }
                CCSlider {
                    id: slider
                    Layout.fillWidth: true
                    Accessible.name: setting.modelData.label
                    from: setting.modelData.min
                    to: setting.modelData.max
                    stepSize: setting.modelData.step
                    value: DockConfig[setting.modelData.key]
                    onMoved: DockConfig.setZoom(setting.modelData.key, value)
                    onStepped: nextValue => DockConfig.setZoom(setting.modelData.key, nextValue)
                }
            }
        }
        CCOutputChooser {
            id: outputChooser
            width: parent.width
            forDock: true
            config: DockConfig
            navigation: dockPage.gridNavigation
        }

        DockAppPicker {
            id: apps
            width: parent.width
            page: dockPage
        }
    }

    // Works from anywhere on this page, not only after scrolling to the catalog.
    Shortcut {
        // Some layer-shell backends do not mark the keyboard-interactive
        // overlay as Qt's active window. The route and visibility gate below
        // still confine this shortcut to the open Dock page.
        context: Qt.ApplicationShortcut
        sequences: [ StandardKey.Find ]
        enabled: !!dockPage.cc?.visible && dockPage.cc.activePage === dockPage && !dockPage.cc.inlineDialogOpen
        onActivated: apps.startSearch()
    }
}
