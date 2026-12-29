pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

Flickable {
    id: pageBar
    property var cc: null
    readonly property var bar: MonitorLayouts.settings(displayPicker.output ?? BarConfig.placement.screen, "bar")
    function edit(key, value) {
        if (displayPicker.local) MonitorLayouts.patch(displayPicker.output, "bar", {[key]:value})
        else if (key === "style") BarConfig.setStyle(value)
        else if (key === "compact") BarConfig.setCompact(value)
        else if (key === "position") BarConfig.setPosition(value)
        else if (key === "workspaceStyle") BarConfig.setWorkspaceStyle(value)
    }
    function cancelInteraction() {
        if (!modulesBoard.armed) return false
        modulesBoard.cancel()
        return true
    }
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageBar
        groups: (displayPicker.local ? [displayPicker, [barSwitch]] : [])
            .concat([styleGrid, [compactSwitch], positionGrid, workspaceGrid],
                displayPicker.local ? [] : [outputChooser.targets, outputChooser.options],
                modulesBoard.navigationGroups, [actionsGrid])
    }
                            anchors.fill: parent
                            clip: true
                            contentWidth: width
                            contentHeight: barCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: barCol
                                width: parent.width
                                spacing: 12
                                bottomPadding: 16

                                CCLayoutDisplayPicker {
                                    id: displayPicker
                                    controller: pageBar.cc
                                    navigation: pageBar.gridNavigation
                                }
                                CCSwitch {
                                    id: barSwitch
                                    width: parent.width
                                    visible: displayPicker.local
                                    text: I18n.t("Показывать панель", "Show bar")
                                    checked: pageBar.bar.enabled
                                    keyboardFocused: pageBar.gridNavigation.focused
                                        && pageBar.gridNavigation.itemAt(pageBar.cc.contentFocusIndex) === barSwitch
                                    onToggled: pageBar.edit("enabled", checked)
                                }
                                Text {
                                    text: I18n.t("Стиль бара", "Bar style")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((14) * FontConfig.scale)
                                    font.bold: true
                                }

                                Item {
                                    width: parent.width
                                    height: styleGrid.implicitHeight

                                    CCTileGrid {
                                        id: styleGrid
                                        objectName: "bar-style-grid"
                                        anchors.top: parent.top
                                        width: parent.width
                                        // Use small descriptive rows rather than tall icon cards.
                                        minTileWidth: Math.round(150 * FontConfig.scale)
                                        maxTileWidth: Math.round(260 * FontConfig.scale)
                                        tileHeight: Math.ceil(64 * FontConfig.scale)
                                        maxColumns: width >= 4 * minTileWidth + 3 * spacing ? 4 : 2
                                        model: [
                                            { id: "islands", icon: "󰕰", label: I18n.t("Островки", "Islands"), note: I18n.t("По секциям", "Sections") },
                                            { id: "dynamic", icon: "󰝰", label: "Dynamic Island", note: I18n.t("Рост от центра", "Grows from center") },
                                            { id: "monolithic", icon: "󰘔", label: I18n.t("Монолитный", "Unified"), note: I18n.t("Плавающий", "Floating") },
                                            { id: "full", icon: "󰍹", label: I18n.t("На всю ширину", "Full width"), note: I18n.t("От края до края", "Edge to edge") }
                                        ]
                                        tileDelegate: CCTile {
                                            required property var modelData
                                            required property int index
                                            Layout.preferredWidth: styleGrid.tileWidth
                                            Layout.preferredHeight: styleGrid.tileHeight
                                            width: styleGrid.tileWidth
                                            height: styleGrid.tileHeight
                                            keyboardFocused: pageBar.gridNavigation.isFocused(styleGrid, index)
                                            active: pageBar.bar.style === modelData.id
                                            inlineContent: true
                                            icon: modelData.icon
                                            text: modelData.label
                                            subtext: modelData.note || ""
                                            onClicked: pageBar.edit("style", modelData.id)
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    wrapMode: Text.Wrap
                                    text: I18n.t("Текущий режим: ", "Current mode: ") + (pageBar.bar.style === "full" ? I18n.t("монолитный на всю ширину (от края до края)", "full width (edge to edge)") : (pageBar.bar.style === "monolithic" ? I18n.t("монолитный (плавающий)", "unified (floating)") : (pageBar.bar.style === "dynamic" ? I18n.t("Dynamic Island (по центру, растёт в обе стороны)", "Dynamic Island (expands from center)") : I18n.t("островки", "islands"))))
                                    color: Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)}

                                // Put the frequently used display-mode switch next
                                // to the bar style instead of below the entire editor.
                                CCSwitch {
                                    id: compactSwitch
                                    objectName: "bar-compact-stats"
                                    width: parent.width
                                    text: I18n.t("Мини-статистика — звук, нагрузка, Wi-Fi",
                                                 "Compact stats — sound, load, Wi-Fi")
                                    checked: pageBar.bar.compact
                                    keyboardFocused: pageBar.gridNavigation.focused
                                        && pageBar.gridNavigation.itemAt(pageBar.cc.contentFocusIndex) === compactSwitch
                                    onToggled: pageBar.edit("compact", checked)
                                }

                                Text {
                                    text: I18n.t("Сторона бара", "Bar edge")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(14 * FontConfig.scale)
                                    font.bold: true
                                }

                                CCTileGrid {
                                    id: positionGrid
                                    objectName: "bar-position-grid"
                                    width: parent.width
                                    minTileWidth: Math.round(105 * FontConfig.scale)
                                    maxTileWidth: Math.round(150 * FontConfig.scale)
                                    maxColumns: width >= 4 * minTileWidth + 3 * spacing ? 4 : 2
                                    tileHeight: Math.round(58 * FontConfig.scale)
                                    model: BarConfig.positions
                                    tileDelegate: CCAction {
                                        kind: CCAction.Preview
                                        id: edgeTile
                                        required property var modelData
                                        required property int index
                                        width: positionGrid.tileWidth
                                        height: positionGrid.tileHeight
                                        Layout.preferredWidth: width
                                        Layout.preferredHeight: height
                                        iconDelegate: CCScreenEdgeIcon {
                                            edge: edgeTile.modelData.id
                                            ink: edgeTile.ink
                                            sizeScale: FontConfig.scale
                                        }
                                        text: modelData.label
                                        active: pageBar.bar.position === modelData.id
                                        keyboardFocused: pageBar.gridNavigation.isFocused(positionGrid, index)
                                        onClicked: pageBar.edit("position", modelData.id)
                                    }
                                }

                                Rectangle { width: parent.width; height: 1; color: Theme.chipFill }

                                Text {
                                    text: I18n.t("Индикаторы рабочих столов", "Workspace indicators")
                                    color: Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round(14 * FontConfig.scale)
                                    font.bold: true
                                }

                                CCTileGrid {
                                    id: workspaceGrid
                                    width: parent.width
                                    minTileWidth: Math.round(112 * FontConfig.scale)
                                    maxTileWidth: Math.round(185 * FontConfig.scale)
                                    maxColumns: 3
                                    tileHeight: Math.round(66 * FontConfig.scale)
                                    model: BarConfig.workspaceStyles
                                    tileDelegate: CCAction {
                                        kind: CCAction.Preview
                                        id: workspaceTile
                                        required property var modelData
                                        required property int index
                                        Layout.preferredWidth: workspaceGrid.tileWidth
                                        Layout.preferredHeight: workspaceGrid.tileHeight
                                        width: workspaceGrid.tileWidth
                                        height: workspaceGrid.tileHeight
                                        iconDelegate: WorkspaceStyleSample { variant: workspaceTile.modelData.id }
                                        text: modelData.label
                                        active: pageBar.bar.workspaceStyle === modelData.id
                                        keyboardFocused: pageBar.gridNavigation.isFocused(workspaceGrid, index)
                                        onClicked: pageBar.edit("workspaceStyle", modelData.id)
                                    }
                                }

                                CCOutputChooser {
                                    id: outputChooser
                                    visible: !displayPicker.local
                                    width: parent.width
                                    config: BarConfig
                                    navigation: pageBar.gridNavigation
                                }

                                CCBarModuleEditor {
                                    id: modulesBoard
                                    output: displayPicker.local ? displayPicker.output : null
                                    width: parent.width
                                    viewport: pageBar
                                    navigation: pageBar.gridNavigation
                                }

                                Item {
                                    width: parent.width
                                    height: actionsGrid.implicitHeight

                                    CCTileGrid {
                                        id: actionsGrid
                                        anchors.top: parent.top
                                        width: parent.width
                                        minTileWidth: Math.round(148 * FontConfig.scale)
                                        maxTileWidth: Math.round(220 * FontConfig.scale)
                                        tileHeight: Math.ceil(56 * FontConfig.scale)
                                        model: ["reset"]
                                        tileDelegate: CCAction {
                                            kind: CCAction.Link
                                            required property var modelData
                                            required property int index
                                            keyboardFocused: pageBar.gridNavigation.isFocused(actionsGrid, index)
                                            Layout.preferredWidth: actionsGrid.tileWidth
                                            Layout.preferredHeight: actionsGrid.tileHeight
                                            width: actionsGrid.tileWidth
                                            height: actionsGrid.tileHeight
                                            inlineContent: true
                                            icon: "󰑓"
                                            text: I18n.t("Сбросить", "Reset")
                                            subtext: I18n.t("порядок и видимость", "order and visibility")
                                            onClicked: {
                                                if (displayPicker.local) MonitorLayouts.patch(displayPicker.output, "bar",
                                                    {moduleOrder:BarConfig.defaultModuleOrder, hiddenModules:[]})
                                                else BarConfig.resetModuleLayout()
                                            }
                                        }
                                    }
                                }
                            }
                        }
