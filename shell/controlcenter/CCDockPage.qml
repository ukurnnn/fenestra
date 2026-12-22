pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import ".."

Flickable {
    id: dockPage
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: dockPage
        groups: [[dockSwitch], [sizeCard], positionGrid, outputChooser.targets, outputChooser.options, appGrid]
    }
    readonly property var appRows: DockConfig.availableApps || []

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
                minTileWidth: 96
                tileHeight: 68
                model: [
                    { id: "bottom", label: I18n.t("Внизу", "Bottom"), icon: "󰅀" },
                    { id: "left", label: I18n.t("Слева", "Left"), icon: "󰅁" },
                    { id: "right", label: I18n.t("Справа", "Right"), icon: "󰅂" },
                    { id: "top", label: I18n.t("Сверху", "Top"), icon: "󰅃" }
                ]
                tileDelegate: CCTile {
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

        Text {
            text: I18n.t("Приложения и порядок в доке", "Dock applications and order")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((12) * FontConfig.scale)
            font.bold: true
        }

        Text {
            text: I18n.t("Клик — закрепить или убрать · стрелки — порядок иконок в доке", "Click to pin or remove. Use arrows to reorder.")
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)}

        Item {
            id: appGridHost
            width: parent.width
            readonly property int maxColumns: Math.max(1, Math.min(
                Math.floor((appGridHost.width + 10) / 130),
                Math.max(1, dockPage.appRows.length)))
            height: appGrid.implicitHeight

            CCTileGrid {
                id: appGrid
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, appGridHost.maxColumns * 120 + (appGridHost.maxColumns - 1) * 10)
                minTileWidth: 120
                tileHeight: 108
                spacing: 10
                maxColumns: appGridHost.maxColumns
                model: dockPage.appRows

                tileDelegate: Rectangle {
                    id: appTile
                    function activate() {
                        const target = DockConfig.canonicalPin(modelData.id)
                        DockConfig.togglePin(modelData.id)
                        const next = dockPage.appRows.findIndex(app => DockConfig.canonicalPin(app.id) === target)
                        if (next >= 0) dockPage.cc.contentFocusIndex = 2 + positionGrid.count + outputChooser.targets.count + outputChooser.options.count + next
                    }
                    required property var modelData
                    required property int index
                    property bool pinned: DockConfig.isPinned(modelData.id)
                    property bool kbdFocused: dockPage.gridNavigation.isFocused(appGrid, index)
                    property string iconName: String(modelData.icon || "")
                    property string iconSource: {
                        if (iconName === "") return ""
                        if (iconName.indexOf("/") !== -1 || iconName.indexOf("file://") === 0)
                            return iconName.indexOf("file://") === 0 ? iconName : ("file://" + iconName)
                        return Quickshell.iconPath(iconName, "application-x-executable")
                    }

                    Layout.preferredWidth: appGrid.tileWidth
                    Layout.preferredHeight: appGrid.tileHeight
                    width: appGrid.tileWidth
                    height: appGrid.tileHeight
                    radius: 14
                    color: (pinned || kbdFocused || appMouse.containsMouse) ? Theme.emphasis(pinned, kbdFocused, appMouse.containsMouse) : Theme.chipFill
                    border.color: kbdFocused ? Theme.accent2 : Theme.chipFillHover
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    ToolTip.text: String(appTile.modelData.name || appTile.modelData.id || "")
                    ToolTip.visible: appMouse.containsMouse
                    ToolTip.delay: 400
                    ToolTip.timeout: 4000

                    MouseArea {
                        id: appMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DockConfig.togglePin(appTile.modelData.id)
                    }
                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        Item {
                            width: Math.round(appGrid.tileHeight * 0.35)
                            height: Math.round(appGrid.tileHeight * 0.35)
                            anchors.horizontalCenter: parent.horizontalCenter

                            IconImage {
                                id: appIcon
                                anchors.fill: parent
                                source: appTile.iconSource
                                visible: appTile.iconSource !== "" && status !== Image.Error
                                asynchronous: true
                                mipmap: true
                                smooth: true
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: appTile.iconSource === "" || appIcon.status === Image.Error
                                text: "󰣆"
                                color: (appTile.pinned || appTile.kbdFocused || appMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((Math.round(appGrid.tileHeight * 0.22)) * FontConfig.scale)}
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.max(20, appGrid.tileWidth - 16)
                            horizontalAlignment: Text.AlignHCenter
                            text: String(appTile.modelData.name || appTile.modelData.id || "")
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            color: (appTile.pinned || appTile.kbdFocused || appMouse.containsMouse) ? Theme.accentInk : Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((11) * FontConfig.scale)
                            elide: Text.ElideRight
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 2

                            Rectangle {
                                visible: appTile.pinned
                                width: 24
                                height: 22
                                radius: 6
                                color: orderLeftMouse.containsMouse ? Theme.chipFillHover : "transparent"
                                opacity: appTile.index > 0 ? 1 : 0.3
                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰁍"
                                    color: (appTile.pinned || appTile.kbdFocused || appMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((12) * FontConfig.scale)}

                                MouseArea {
                                    id: orderLeftMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: appTile.pinned && appTile.index > 0
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: DockConfig.movePinnedApp(appTile.index, appTile.index - 1)
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: appTile.pinned ? "󰅒" : "󰅓"
                                color: (appTile.pinned || appTile.kbdFocused || appMouse.containsMouse) ? Theme.accentInk : (appTile.pinned ? Theme.accent : Theme.fgMuted)
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((14) * FontConfig.scale)}

                            Rectangle {
                                visible: appTile.pinned
                                width: 24
                                height: 22
                                radius: 6
                                color: orderRightMouse.containsMouse ? Theme.chipFillHover : "transparent"
                                opacity: appTile.index < DockConfig.resolvedPins.length - 1 ? 1 : 0.3
                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰁔"
                                    color: (appTile.pinned || appTile.kbdFocused || appMouse.containsMouse) ? Theme.accentInk : Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((12) * FontConfig.scale)}

                                MouseArea {
                                    id: orderRightMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: appTile.pinned && appTile.index < DockConfig.resolvedPins.length - 1
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: DockConfig.movePinnedApp(appTile.index, appTile.index + 1)
                                }
                            }
                        }
                    }

                }
            }
        }

        Text {
            width: parent.width
            text: I18n.t("Без доступных закреплённых приложений док показывает кнопку запуска программ.",
                         "When no pinned apps are available, the dock shows the launcher button.")
            visible: DockConfig.resolvedPins.length === 0
            color: Theme.yellow
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)
            wrapMode: Text.Wrap
        }
    }
}
