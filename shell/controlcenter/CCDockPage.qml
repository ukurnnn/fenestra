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
        groups: [[dockSwitch], [sizeCard], positionGrid, outputChooser.targets, outputChooser.options].concat(apps.navigationGroups)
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
            text: I18n.t("Размер дока", "Dock size")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((12) * FontConfig.scale)
            font.bold: true
        }

        Rectangle {
            id: sizeCard
            function activate() {
                const sizes = [28, 36, 44]
                DockConfig.setIconSize(sizes[(sizes.indexOf(DockConfig.effectiveIconSize) + 1) % sizes.length])
            }
            width: parent.width
            height: 52
            radius: 14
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

                Slider {
                    id: sizeSlider
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 70
                    height: 24
                    from: 24
                    to: 56
                    stepSize: 2
                    value: DockConfig.effectiveIconSize
                    onMoved: DockConfig.setIconSize(Math.round(value))

                    background: Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: sizeSlider.width
                        height: 6
                        radius: 3
                        color: Theme.bg
                        Rectangle {
                            width: sizeSlider.visualPosition * parent.width
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }
                    }
                    handle: Rectangle {
                        x: sizeSlider.visualPosition * (sizeSlider.width - width)
                        y: (sizeSlider.height - height) / 2
                        width: 14
                        height: 14
                        radius: 7
                        color: Theme.accent2
                        border.color: Theme.bg
                        border.width: 1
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
                    icon: modelData.icon
                    iconPixelSize: 24
                    text: modelData.label
                    onClicked: DockConfig.setPosition(modelData.id)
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
