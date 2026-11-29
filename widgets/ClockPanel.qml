pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import ".."

PanelWindow {
    id: root

    function normalizeDockEdge(v) {
        return ["top", "left", "right", "bottom"].indexOf(v) !== -1 ? v : "bottom"
    }
    readonly property string dockEdge: DockConfig.enabled && DockConfig.resolvedPins.length > 0
                                       ? normalizeDockEdge(DockConfig.position) : ""
    readonly property int dockThickness: root.dockEdge !== "" ? Math.round(DockConfig.iconSize * 1.9) + 8 : 0
    readonly property int barReserve: BarConfig.style === "full" ? 52 : 60
    readonly property int topReserve: root.barReserve + (root.dockEdge === "top" ? root.dockThickness + 8 : 0)
    readonly property int bottomReserve: root.dockEdge === "bottom" ? root.dockThickness + 12 : 12
    readonly property int leftReserve: root.dockEdge === "left" ? root.dockThickness + 12 : 12
    readonly property int rightReserve: root.dockEdge === "right" ? root.dockThickness + 12 : 12
    readonly property real snapRadius: 12

    readonly property int cardWidth: WidgetConfig.clockStyle === "analog" ? 120 : 184
    readonly property int cardHeight: WidgetConfig.clockStyle === "analog" ? 120 : 112
    readonly property int pad: 12
    readonly property int surfaceWidth: root.cardWidth + root.pad * 2
    readonly property int surfaceHeight: root.cardHeight + root.pad * 2

    property bool dragging: false
    property real dragMouseX: 0
    property real dragMouseY: 0
    property real dragOriginX: 0
    property real dragOriginY: 0

    function snapTo(value, target) {
        return Math.abs(value - target) <= root.snapRadius ? target : value
    }
    function clampTo(value, min, max) {
        return Math.max(min, Math.min(Math.max(min, max), value))
    }
    function resolveX() {
        var x = WidgetConfig.clockPosition === "custom"
            ? WidgetConfig.clockX * root.width
            : (WidgetConfig.clockPosition === "top-left" || WidgetConfig.clockPosition === "bottom-left"
               ? root.leftReserve : root.width - root.rightReserve - root.surfaceWidth)
        x = root.snapTo(x, root.leftReserve)
        x = root.snapTo(x, root.width - root.rightReserve - root.surfaceWidth)
        return root.clampTo(x, root.leftReserve, root.width - root.rightReserve - root.surfaceWidth)
    }
    function resolveY() {
        var y = WidgetConfig.clockPosition === "custom"
            ? WidgetConfig.clockY * root.height
            : (WidgetConfig.clockPosition === "top-left" || WidgetConfig.clockPosition === "top-right"
               ? root.topReserve : root.height - root.bottomReserve - root.surfaceHeight)
        y = root.snapTo(y, root.topReserve)
        y = root.snapTo(y, root.height - root.bottomReserve - root.surfaceHeight)
        return root.clampTo(y, root.topReserve, root.height - root.bottomReserve - root.surfaceHeight)
    }

    function beginDrag(mx, my) {
        root.dragging = true
        root.dragMouseX = mx
        root.dragMouseY = my
        root.dragOriginX = surface.x
        root.dragOriginY = surface.y
    }
    function moveDrag(mx, my) {
        if (!root.dragging) return
        var x = root.dragOriginX + mx - root.dragMouseX
        var y = root.dragOriginY + my - root.dragMouseY
        x = root.clampTo(root.snapTo(root.snapTo(x, root.leftReserve),
                                    root.width - root.rightReserve - root.surfaceWidth),
                         root.leftReserve, root.width - root.rightReserve - root.surfaceWidth)
        y = root.clampTo(root.snapTo(root.snapTo(y, root.topReserve),
                                    root.height - root.bottomReserve - root.surfaceHeight),
                         root.topReserve, root.height - root.bottomReserve - root.surfaceHeight)
        WidgetConfig.previewCustomPosition("clock", x / root.width, y / root.height)
    }
    function endDrag() {
        if (!root.dragging) return
        root.dragging = false
        WidgetConfig.setCustomPosition("clock", WidgetConfig.clockX, WidgetConfig.clockY)
    }

    anchors { top: true; bottom: true; left: true; right: true }
    implicitWidth: 0
    implicitHeight: 0
    visible: WidgetConfig.clocksEnabled
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop-clock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region { item: surface }

    Rectangle {
        id: surface
        width: root.surfaceWidth
        height: root.surfaceHeight
        x: root.resolveX()
        y: root.resolveY()
        radius: 18
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.94)
        border.color: WidgetConfig.editMode ? Theme.accent : Theme.surface1
        border.width: WidgetConfig.editMode ? 2 : 1

        Behavior on border.color { ColorAnimation { duration: 140 } }

        Component {
            id: digitalClock
            DigitalClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                showSeconds: WidgetConfig.clockShowSeconds
            }
        }

        Component {
            id: analogClock
            AnalogClockWidget {
                width: root.cardWidth
                height: root.cardHeight
                showSeconds: WidgetConfig.clockShowSeconds
            }
        }

        Loader {
            anchors.centerIn: parent
            sourceComponent: WidgetConfig.clockStyle === "analog" ? analogClock : digitalClock
        }

        MouseArea {
            anchors.fill: parent
            enabled: WidgetConfig.editMode
            z: 10
            cursorShape: Qt.SizeAllCursor
            onPressed: root.beginDrag(mouse.x, mouse.y)
            onPositionChanged: root.moveDrag(mouse.x, mouse.y)
            onReleased: root.endDrag()
            onCanceled: root.endDrag()
        }
    }
}
