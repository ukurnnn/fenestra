pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland
import "dock-config.js" as DockConfigJs
import "."

PanelWindow {
    id: root

    readonly property string normalizedEdge: DockConfigJs.normalizePosition(DockConfig.position)
    readonly property bool vertical: normalizedEdge === "left" || normalizedEdge === "right"
    readonly property bool topEdge: normalizedEdge === "top"
    // The bar is a normal exclusive-zone surface; the dock is an auto-hiding
    // overlay, so it keeps exclusiveZone 0 and positions itself below the bar
    // instead of reserving screen space while hidden.
    readonly property int barReserve: BarConfig.style === "full" ? 44 : 52
    readonly property int barOffset: topEdge ? root.barReserve : 0
    readonly property int iconCellSize: DockConfig.iconSize
    readonly property real iconFill: 0.76
    readonly property int iconGap: Math.round(iconCellSize * 0.11)
    readonly property int iconInset: Math.round(iconCellSize * (1 - root.iconFill))
    readonly property int dockPadding: Math.round(iconCellSize * 0.22)
    readonly property int dockRadius: Math.round(iconCellSize * 0.3)
    readonly property int hiddenDirection: root.revealed ? 0 : (root.normalizedEdge === "bottom" || root.normalizedEdge === "right" ? 1 : -1)
    readonly property int dockW: root.vertical ? root.iconCellSize + root.dockPadding * 2 : dockRow.implicitWidth + root.dockPadding * 2
    readonly property int dockH: root.vertical ? dockRow.implicitHeight + root.dockPadding * 2 : root.iconCellSize + root.dockPadding * 2
    // Center the vertical dock in the area below the bar; if it is taller than
    // that area, pin it to the top of the usable region instead of clipping it
    // under the bar.
    readonly property real verticalDockY: root.barReserve + Math.max(0, (root.height - root.barReserve - root.dockH) / 2)

    anchors { top: true; bottom: true; left: true; right: true }
    property int stripHeight: 12
    readonly property int stripExtra: 24
    implicitWidth: 0
    implicitHeight: 0
    color: "transparent"
    visible: DockConfig.resolvedPins.length > 0
    exclusiveZone: 0
    WlrLayershell.namespace: "quickshell-dock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        Region { item: stripMouse }
        Region { item: root.revealed ? dockMouse : null }
        Region { item: root.revealed ? dockSurface : null }
    }

    BackgroundEffect.blurRegion: Region {
        Region {
            item: Theme.glassEnabled && Theme.glassBlur && root.revealed && dockSurface.visible ? dockSurface : null
            radius: dockSurface.radius
        }
    }

    property bool revealed: false
    property var runningIds: ({})
    property bool dragging: false
    readonly property bool hovered: stripMouse.containsMouse || dockMouse.containsMouse || dockHover.hovered

    function cancelHide() { hideTimer.stop() }
    function scheduleHide() { hideTimer.restart() }
    function syncHover() {
        if (root.dragging) return
        if (root.hovered) {
            root.cancelHide()
            root.revealed = true
        } else {
            root.scheduleHide()
        }
    }

    Timer {
        id: hideTimer
        interval: 300
        repeat: false
        onTriggered: if (!root.dragging && !root.hovered) root.revealed = false
    }

    onVisibleChanged: if (!visible) root.revealed = false

    // Qt sends `entered` to the new MouseArea before `exited` to the old one,
    // so both handlers defer the decision until the hover state has settled.
    // Зона показа дока — только у его собственной позиции, а не по всему краю.
    MouseArea {
        id: stripMouse
        x: {
            if (root.normalizedEdge === "left") return 0
            if (root.normalizedEdge === "right") return parent.width - root.stripHeight
            return Math.max(0, (parent.width - root.dockW) / 2 - root.stripExtra)
        }
        y: {
            if (root.vertical) return Math.max(root.barReserve, root.verticalDockY - root.stripExtra)
            return root.topEdge ? root.barOffset : parent.height - root.stripHeight
        }
        width: root.vertical ? root.stripHeight
                             : Math.min(parent.width, root.dockW + root.stripExtra * 2)
        height: root.vertical
                    ? Math.min(Math.max(0, parent.height - root.barReserve), root.dockH + root.stripExtra * 2)
                    : root.stripHeight
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: Qt.callLater(root.syncHover)
        onExited: Qt.callLater(root.syncHover)
    }

    MouseArea {
        id: dockMouse
        x: {
            if (root.vertical) return root.normalizedEdge === "left" ? 0 : parent.width - root.dockW - root.stripHeight
            return (parent.width - root.dockW) / 2
        }
        y: {
            if (root.vertical) return root.verticalDockY
            return root.topEdge ? root.barOffset : parent.height - root.stripHeight - root.dockH
        }
        width: root.vertical ? root.dockW + root.stripHeight : root.dockW
        height: root.vertical ? root.dockH : root.dockH + root.stripHeight
        enabled: root.revealed
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        cursorShape: {
            if (!containsMouse) return Qt.ArrowCursor
            var p = dockRow.mapFromItem(dockMouse, mouseX, mouseY)
            return (p.x >= 0 && p.x < dockRow.width && p.y >= 0 && p.y < dockRow.height)
                ? Qt.PointingHandCursor : Qt.ArrowCursor
        }
        onEntered: Qt.callLater(root.syncHover)
        onExited: Qt.callLater(root.syncHover)
    }

    Process {
        id: windowsProc
        command: ["niri", "msg", "--json", "windows"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var ids = {}
                try {
                    var windows = JSON.parse(this.text || "[]")
                    for (var i = 0; i < windows.length; i++) {
                        var w = windows[i] || {}
                        if (w.app_id) ids[String(w.app_id).replace(/\.desktop$/, "").toLowerCase()] = true
                    }
                } catch (e) {
                    return
                }
                root.runningIds = ids
            }
        }
    }

    Timer {
        interval: 10000
        running: root.visible
        repeat: true
        onTriggered: windowsProc.running = true
    }

    Component.onCompleted: windowsProc.running = true

    GlassSurface {
        id: dockSurface
        x: {
            if (root.vertical) {
                var shift = root.hiddenDirection * (root.dockW + root.stripHeight + 4)
                return root.normalizedEdge === "left" ? root.stripHeight + shift : parent.width - root.stripHeight - root.dockW + shift
            }
            return (parent.width - root.dockW) / 2
        }
        y: {
            if (!root.vertical) {
                var shift = root.hiddenDirection * (root.dockH + root.stripHeight + 4)
                return root.topEdge ? root.barOffset + root.stripHeight + shift : parent.height - root.stripHeight - root.dockH + shift
            }
            return root.verticalDockY
        }
        width: root.dockW
        height: root.dockH
        radius: root.dockRadius
        base: Theme.glassPanel
        edge: Theme.glassBorder
        borderWidth: 1
        highlight: true
        sheen: false
        opacity: root.revealed ? 1 : 0
        scale: Theme.reducedMotion ? 1 : (root.revealed ? 1 : 0.96)

        HoverHandler {
            id: dockHover
            onHoveredChanged: {
                if (hovered) root.cancelHide()
                else root.scheduleHide()
            }
        }

        Behavior on x { NumberAnimation { duration: Theme.motionDuration(220); easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: Theme.motionDuration(220); easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFade } }
        Behavior on scale { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

        GridLayout {
            id: dockRow
            anchors.centerIn: parent
            columns: root.vertical ? 1 : Math.max(1, dockIcons.count)
            rows: root.vertical ? Math.max(1, dockIcons.count) : 1
            flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
            rowSpacing: root.iconGap
            columnSpacing: root.iconGap

            Repeater {
                id: dockIcons
                model: DockConfig.resolvedPins

                delegate: Item {
                    id: iconDelegate
                    required property var modelData
                    required property int index
                    property var entry: modelData
                    property bool dragged: false
                    property bool hovered: {
                        if (!dockMouse.containsMouse) return false
                        var p = iconDelegate.mapFromItem(dockMouse, dockMouse.mouseX, dockMouse.mouseY)
                        return p.x >= 0 && p.x < iconDelegate.width && p.y >= 0 && p.y < iconDelegate.height
                    }
                    z: iconMouse.drag.active ? 2 : 0
                    opacity: iconMouse.drag.active ? 0.8 : 1
                    property string iconName: String(entry.icon || "")
                    property string iconSource: {
                        if (iconName === "") return ""
                        if (iconName.indexOf("/") !== -1 || iconName.indexOf("file://") === 0)
                            return iconName.indexOf("file://") === 0 ? iconName : ("file://" + iconName)
                        return Quickshell.iconPath(iconName, "application-x-executable")
                    }
                    property string normalizedId: String(entry.id || "").replace(/\.desktop$/, "").toLowerCase()

                    width: root.iconCellSize
                    height: root.iconCellSize
                    Layout.preferredWidth: root.iconCellSize
                    Layout.preferredHeight: root.iconCellSize
                    Layout.maximumWidth: root.iconCellSize
                    Layout.maximumHeight: root.iconCellSize
                    Layout.alignment: Qt.AlignCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.round(root.iconCellSize * 0.28)
                        color: iconDelegate.hovered ? Theme.glassCardHover : "transparent"
                    }

                    Item {
                        width: parent.width - root.iconInset
                        height: parent.height - root.iconInset
                        anchors.centerIn: parent
                        scale: Theme.reducedMotion ? 1 : (iconDelegate.hovered && !iconMouse.drag.active ? 1.14 : 1.0)
                        transformOrigin: Item.Center
                        Behavior on scale { NumberAnimation { duration: Theme.motionDuration(140); easing.type: Easing.OutCubic } }

                        IconImage {
                            id: dockIcon
                            anchors.fill: parent
                            source: iconDelegate.iconSource
                            visible: iconDelegate.iconSource !== "" && status !== Image.Error
                            asynchronous: true
                            mipmap: true
                            smooth: true
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: iconDelegate.iconSource === "" || dockIcon.status === Image.Error
                            text: "󰣆"
                            color: Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((Math.round(root.iconCellSize * root.iconFill * 0.82)) * FontConfig.scale)}
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Math.round(root.iconCellSize * 0.055)
                        width: Math.round(root.iconCellSize * 0.11)
                        height: Math.round(root.iconCellSize * 0.11)
                        radius: width / 2
                        color: Theme.accent
                        visible: root.runningIds[iconDelegate.normalizedId] === true
                    }

                    MouseArea {
                        id: iconMouse
                        anchors.fill: parent
                        hoverEnabled: false
                        drag.target: iconDelegate
                        drag.axis: root.vertical ? Drag.YAxis : Drag.XAxis
                        drag.threshold: 8
                        drag.onActiveChanged: {
                            root.dragging = drag.active
                            if (drag.active) root.cancelHide()
                        }
                        onPressed: iconDelegate.dragged = false
                        onPositionChanged: if (drag.active) iconDelegate.dragged = true
                        onReleased: {
                            var step = root.iconCellSize + root.iconGap
                            var pos = root.vertical ? iconDelegate.y : iconDelegate.x
                            var target = Math.round(pos / step)
                            if (target < 0) target = 0
                            if (target > dockIcons.count - 1) target = dockIcons.count - 1
                            var sourceIndex = iconDelegate.index
                            var wasDragged = iconDelegate.dragged
                            iconDelegate.dragged = false
                            if (wasDragged && target !== sourceIndex) {
                                DockConfig.movePinnedApp(sourceIndex, target)
                                dockRow.forceLayout()
                            } else {
                                if (root.vertical) iconDelegate.y = sourceIndex * step
                                else iconDelegate.x = sourceIndex * step
                            }
                            root.dragging = false
                            if (!root.hovered) root.scheduleHide()
                        }
                        onClicked: {
                            if (iconDelegate.dragged) return
                            try { iconDelegate.entry.execute() } catch (e) {}
                        }
                    }
                }
            }
        }
    }
}
