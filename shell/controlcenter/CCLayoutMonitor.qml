pragma ComponentBehavior: Bound
import QtQuick
import ".."
import "../widgets/WidgetGeometry.js" as Geometry

// A plan, not a wallpaper thumbnail. Every widget rectangle comes directly
// from the live layer surface, including corner anchors and temporary drags.
Rectangle {
    id: plan
    required property var output
    required property var controller
    required property string selection
    signal picked(string part)
    readonly property int ow: Math.max(1, output?.width ?? 1)
    readonly property int oh: Math.max(1, output?.height ?? 1)
    readonly property string barEdge: BarConfig.edgeOn(output)
    readonly property string dockEdge: DockConfig.edgeOn(output)
    readonly property var clockRect: controller?.clockWidgetRect ?? Qt.rect(0, 0, 0, 0)
    readonly property var statsRect: controller?.statsWidgetRect ?? Qt.rect(0, 0, 0, 0)
    function same(a, b) { return !!a && !!b && a.name === b.name }
    readonly property bool clockHere: same(output, controller?.clockWidgetScreen) && WidgetConfig.clocksEnabled
    readonly property bool statsHere: same(output, controller?.statsWidgetScreen) && WidgetConfig.statsEnabled
    readonly property var safe: {
        const clockSafe = controller?.clockWidgetSafeRect
        const statsSafe = controller?.statsWidgetSafeRect
        if (clockHere && clockSafe?.width > 0 && clockSafe?.height > 0)
            return clockSafe
        if (statsHere && statsSafe?.width > 0 && statsSafe?.height > 0)
            return statsSafe
        const dock = dockEdge ? Math.round(DockConfig.effectiveIconSize * 1.9) + 8 : 0
        const r = Geometry.insets(ow, oh, barEdge, BarConfig.panelThickness, dockEdge, dock)
        return Qt.rect(r.left, r.top, Math.max(0, ow - r.left - r.right), Math.max(0, oh - r.top - r.bottom))
    }

    implicitHeight: Math.round(160 * FontConfig.scale)
    color: Theme.glassPanelStrong
    border.color: Theme.glassBorderStrong
    radius: Theme.tileRadius
    clip: true
    readonly property bool gridPreview: (clockHere || statsHere) && WidgetConfig.gridVisible
    readonly property color ink: controller?.labelInk ?? Theme.fg
    readonly property color secondaryInk: controller?.detailInk ?? Theme.fg
    readonly property bool wide: width >= 426 * FontConfig.scale
    readonly property real pad: Math.min(12 * FontConfig.scale, width / 10)
    readonly property real viewportWidth: Math.max(1, (wide ? width * 0.62 : width) - 2 * pad)
    readonly property real ratio: Math.max(0, Math.min(viewportWidth / ow, (height - 2 * pad) / oh))

    Rectangle {
        id: screenFrame
        x: plan.wide ? (plan.width * 0.62 - width) / 2 : (plan.width - width) / 2
        y: (plan.height - height) / 2
        width: plan.ow * plan.ratio
        height: plan.oh * plan.ratio
        color: Theme.chipFill
        border.color: plan.secondaryInk
        radius: 3
        clip: true

        Item {
            id: lattice
            visible: plan.gridPreview
            x: plan.safe.x * plan.ratio
            y: plan.safe.y * plan.ratio
            width: plan.safe.width * plan.ratio
            height: plan.safe.height * plan.ratio
            clip: true
            // At thumbnail sizes show every nth line, keeping the real origin.
            readonly property real step: Math.max(1, WidgetConfig.gridSize * plan.ratio)
            readonly property real interval: step * Math.max(1, Math.ceil(5 / step))
            Repeater {
                model: lattice.visible ? Math.min(150, Math.ceil(lattice.width / lattice.interval) + 1) : 0
                Rectangle {
                    required property int index
                    x: Math.round(index * lattice.interval)
                    width: 1; height: lattice.height
                    color: plan.secondaryInk; opacity: 0.13
                }
            }
            Repeater {
                model: lattice.visible ? Math.min(100, Math.ceil(lattice.height / lattice.interval) + 1) : 0
                Rectangle {
                    required property int index
                    y: Math.round(index * lattice.interval)
                    width: lattice.width; height: 1
                    color: plan.secondaryInk; opacity: 0.13
                }
            }
        }

        component Mark: Rectangle {
            id: mark
            required property string part
            required property string title
            readonly property bool selected: plan.selection === part
            readonly property color ink: Theme.tileInk(selected, hit.containsMouse, false, color)
            property bool hotspot: true
            radius: Math.min(4, width / 3, height / 3)
            color: Theme.tileFill(selected, hit.containsMouse)
            border.width: selected ? 2 : 1
            border.color: selected ? Theme.accent : plan.secondaryInk
            Accessible.role: Accessible.Button
            Accessible.name: title
            Accessible.onPressAction: plan.picked(part)
            MouseArea {
                id: hit
                anchors.fill: parent
                anchors.margins: -2
                enabled: mark.hotspot
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: plan.picked(mark.part)
            }
        }

        component EdgeMark: Mark {
            id: edgeMark
            required property string edge
            property real thickness: 8
            property real fraction: 0.9
            property real inset: 0
            readonly property bool vertical: edge === "left" || edge === "right"
            width: Math.min(screenFrame.width, vertical ? thickness : Math.max(1, screenFrame.width * fraction))
            height: Math.min(screenFrame.height, vertical ? Math.max(1, screenFrame.height * fraction) : thickness)
            x: vertical ? (edge === "left" ? inset : screenFrame.width - inset - width) : (screenFrame.width - width) / 2
            y: !vertical ? (edge === "top" ? inset : screenFrame.height - inset - height) : (screenFrame.height - height) / 2
            visible: edge !== ""
        }
        EdgeMark {
            id: bar
            part: "bar"; title: I18n.t("Панель", "Bar")
            edge: plan.barEdge
            thickness: Math.max(4, BarConfig.panelThickness * plan.ratio)
            fraction: BarConfig.style === "full" ? 1 : BarConfig.style === "dynamic" ? 0.68 : 0.96
            // The miniatures communicate grouping, not fictitious module icons.
            readonly property bool islands: BarConfig.style === "islands"
            color: islands ? "transparent" : Theme.tileFill(selected, false)
            border.width: islands ? 0 : (selected ? 2 : 1)
            Repeater {
                model: ["left", "center", "right"]
                Rectangle {
                    required property int index
                    required property string modelData
                    readonly property int n: BarConfig.visualOrder(modelData).length
                    readonly property real length: bar.vertical ? bar.height : bar.width
                    readonly property real span: Math.min(length * 0.3, (n + 0.4) * Math.max(3, bar.thickness * 1.12))
                    readonly property real along: index === 0 ? 1 : index === 2 ? length - span - 1 : (length - span) / 2
                    visible: n > 0
                    x: bar.vertical ? 0 : along; y: bar.vertical ? along : 0
                    width: bar.vertical ? bar.width : span; height: bar.vertical ? span : bar.height
                    radius: Math.min(4, width / 2, height / 2)
                    color: bar.islands ? Theme.tileFill(bar.selected, false) : "transparent"
                    border.width: bar.islands ? 1 : 0
                    border.color: bar.selected ? Theme.accent : plan.secondaryInk
                    Rectangle {
                        anchors.centerIn: parent
                        width: bar.vertical ? 2 : parent.width * 0.67
                        height: bar.vertical ? parent.height * 0.67 : 2
                        radius: 1
                        color: bar.selected ? Theme.accent : plan.secondaryInk
                        opacity: 0.7
                    }
                }
            }
        }
        EdgeMark {
            id: dock
            part: "dock"; title: I18n.t("Док", "Dock")
            edge: plan.dockEdge
            thickness: Math.max(4, DockConfig.effectiveIconSize * plan.ratio)
            fraction: 0.34
            inset: (plan.barEdge === edge ? BarConfig.panelThickness * plan.ratio : 0) + 1
            Grid {
                anchors.centerIn: parent
                columns: dock.vertical ? 1 : 3
                spacing: 2
                Repeater {
                    model: 3
                    Rectangle { width: Math.max(2, Math.min(5, dock.thickness - 3)); height: width; radius: 1; color: dock.ink }
                }
            }
        }
        component WidgetMark: Mark {
            required property var bounds
            x: bounds.x * plan.ratio
            y: bounds.y * plan.ratio
            width: bounds.width * plan.ratio
            height: bounds.height * plan.ratio
        }
        WidgetMark {
            id: stats
            part: "stats"; title: I18n.t("Мониторинг", "System monitor")
            bounds: plan.statsRect; visible: plan.statsHere && width > 0 && height > 0
            Row {
                anchors.centerIn: parent
                visible: stats.width >= 12 && stats.height >= 8
                height: Math.max(4, Math.min(12, stats.height - 4))
                spacing: 1
                Repeater {
                    model: [0.42, 0.72, 0.55, 1]
                    Rectangle {
                        required property real modelData
                        anchors.bottom: parent.bottom
                        width: Math.max(1, Math.min(3, stats.width / 12))
                        height: Math.max(1, parent.height * modelData)
                        color: stats.ink; radius: 1
                    }
                }
            }
        }
        WidgetMark {
            id: clock
            part: "clock"; title: I18n.t("Часы", "Clock")
            bounds: plan.clockRect; visible: plan.clockHere && width > 0 && height > 0
            Rectangle {
                anchors.centerIn: parent
                visible: clock.width >= 12 && clock.height >= 9
                width: Math.max(5, Math.min(12, clock.height - 4, clock.width - 4)); height: width
                radius: width / 2; color: "transparent"; border.color: clock.ink
                Rectangle { x: parent.width / 2; y: parent.height / 4; width: 1; height: Math.max(1, parent.height / 4); color: clock.ink }
                Rectangle { x: parent.width / 2; y: parent.height / 2; width: Math.max(1, parent.width / 4); height: 1; color: clock.ink }
            }
        }
    }

    Column {
        visible: plan.wide
        x: plan.width * 0.62 + plan.pad / 2
        width: Math.max(0, plan.width - x - plan.pad)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5
        Text {
            width: parent.width; elide: Text.ElideRight
            text: plan.output?.name || "—"
            font.family: FontConfig.family; font.bold: true; font.pixelSize: Math.round(14 * FontConfig.scale)
            color: plan.ink
        }
        Text {
            width: parent.width; wrapMode: Text.Wrap
            text: plan.ow + " × " + plan.oh
                + (plan.gridPreview ? I18n.t(" · сетка (эскиз)", " · grid preview") : "")
            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
            color: plan.secondaryInk
        }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            readonly property string name: plan.selection === "clock" ? I18n.t("Часы", "Clock")
                : plan.selection === "stats" ? I18n.t("Мониторинг", "System monitor")
                : plan.selection === "bar" ? I18n.t("Панель", "Bar") : I18n.t("Док", "Dock")
            text: I18n.t("Выбрано: ", "Selected: ") + name
            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
            color: plan.ink
        }
        Text {
            width: parent.width; wrapMode: Text.WordWrap
            text: I18n.t("Нажми на элемент схемы, чтобы настроить его.", "Select an item on the map to edit it.")
            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
            color: plan.secondaryInk
        }
    }
}
