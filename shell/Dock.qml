pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import "dock-config.js" as DockConfigJs
import "."

PanelWindow {
    id: root

    readonly property string normalizedEdge: DockConfigJs.normalizePosition(DockConfig.effectivePosition)
    readonly property bool vertical: normalizedEdge === "left" || normalizedEdge === "right"
    readonly property bool topEdge: normalizedEdge === "top"
    // The bar is a normal exclusive-zone surface; the dock is an auto-hiding
    // overlay, so it keeps exclusiveZone 0 and positions itself below the bar
    // instead of reserving screen space while hidden.
    property var statusBarPanel: null
    readonly property int barReserve: statusBarPanel?.visible && BarConfig.edgeOn(root.screen) !== "" ? BarConfig.panelThickness : 0
    readonly property int barOffset: root.normalizedEdge === BarConfig.effectivePosition ? root.barReserve : 0
    readonly property int topReserve: BarConfig.effectivePosition === "top" ? root.barReserve : 0
    readonly property int bottomReserve: BarConfig.effectivePosition === "bottom" ? root.barReserve : 0
    readonly property int leftReserve: BarConfig.effectivePosition === "left" ? root.barReserve : 0
    readonly property int rightReserve: BarConfig.effectivePosition === "right" ? root.barReserve : 0
    readonly property int iconCellSize: DockConfig.effectiveIconSize
    readonly property real iconFill: 0.76
    readonly property int iconGap: Math.round(iconCellSize * 0.11)
    readonly property int iconInset: Math.round(iconCellSize * (1 - root.iconFill))
    readonly property int dockPadding: Math.round(iconCellSize * 0.22)
    readonly property int dockRadius: Math.round(iconCellSize * 0.3)
    readonly property int hiddenDirection: root.revealed ? 0 : (root.normalizedEdge === "bottom" || root.normalizedEdge === "right" ? 1 : -1)
    // Bound the long axis to this output's usable extent, not the number of pins.
    // The short dock retains its original icon size and centered footprint.
    readonly property int dockW: root.vertical ? root.iconCellSize + root.dockPadding * 2
        : Math.min(Math.max(0, width - leftReserve - rightReserve), dockRow.implicitWidth + root.dockPadding * 2)
    readonly property int dockH: !root.vertical ? root.iconCellSize + root.dockPadding * 2
        : Math.min(Math.max(0, height - topReserve - bottomReserve), dockRow.implicitHeight + root.dockPadding * 2)
    readonly property real verticalDockY: root.topReserve + Math.max(0, (root.height - root.topReserve - root.bottomReserve - root.dockH) / 2)
    readonly property real horizontalDockX: root.leftReserve + Math.max(0, (root.width - root.leftReserve - root.rightReserve - root.dockW) / 2)

    anchors { top: true; bottom: true; left: true; right: true }
    property int stripHeight: 12
    readonly property int stripExtra: 24
    implicitWidth: 0
    implicitHeight: 0
    color: "transparent"
    screen: DockConfig.placement.screen
    visible: !!DockConfig.placement.screen && !DockConfig.placement.remapping && DockConfig.effectiveEnabled && !DockConfig.presentation.suppressed
    signal launcherRequested()
    readonly property bool launcherOnly: DockConfig.resolvedPins.length === 0
    exclusionMode: ExclusionMode.Ignore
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
    readonly property var runningIds: {
        const ids = Object.create(null)
        if (root.visible) {
            for (const win of CompositorService.windows) {
                if (!win.app_id) continue
                const key = DockConfig.canonicalPin(win.app_id)
                if (!ids[key]) ids[key] = []
                ids[key].push(win)
            }
        }
        return ids
    }

    function activate(entry, newInstance) {
        if (root.launcherOnly) {
            root.launcherRequested()
            return
        }
        const windows = root.runningIds[DockConfig.canonicalPin(entry.id)]
        if (!newInstance && windows?.length) {
            const next = (windows.findIndex(w => w.is_focused) + 1) % windows.length
            const command = CompositorService.focusWindowCommand(windows[next].id)
            if (command.length) Quickshell.execDetached(command)
        } else {
            entry.execute()
        }
    }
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
            if (root.normalizedEdge === "left") return root.barOffset
            if (root.normalizedEdge === "right") return parent.width - root.barOffset - root.stripHeight
            return Math.max(root.leftReserve, root.horizontalDockX - root.stripExtra)
        }
        y: {
            if (root.vertical) return Math.max(root.topReserve, root.verticalDockY - root.stripExtra)
            return root.topEdge ? root.barOffset : parent.height - root.barOffset - root.stripHeight
        }
        width: root.vertical ? root.stripHeight
                             : Math.min(Math.max(0, parent.width - root.leftReserve - root.rightReserve), root.dockW + root.stripExtra * 2)
        height: root.vertical
                    ? Math.min(Math.max(0, parent.height - root.topReserve - root.bottomReserve), root.dockH + root.stripExtra * 2)
                    : root.stripHeight
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: Qt.callLater(root.syncHover)
        onExited: Qt.callLater(root.syncHover)
    }

    MouseArea {
        id: dockMouse
        x: {
            if (root.vertical) return root.normalizedEdge === "left" ? root.barOffset : parent.width - root.barOffset - root.dockW - root.stripHeight
            return root.horizontalDockX
        }
        y: {
            if (root.vertical) return root.verticalDockY
            return root.topEdge ? root.barOffset : parent.height - root.barOffset - root.stripHeight - root.dockH
        }
        width: root.vertical ? root.dockW + root.stripHeight : root.dockW
        height: root.vertical ? root.dockH : root.dockH + root.stripHeight
        enabled: root.revealed
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: Qt.callLater(root.syncHover)
        onExited: Qt.callLater(root.syncHover)
    }

    GlassSurface {
        id: dockSurface
        x: {
            if (root.vertical) {
                let shift = root.hiddenDirection * (root.dockW + root.stripHeight + 4)
                return root.normalizedEdge === "left" ? root.barOffset + root.stripHeight + shift : parent.width - root.barOffset - root.stripHeight - root.dockW + shift
            }
            return root.horizontalDockX
        }
        y: {
            if (!root.vertical) {
                let shift = root.hiddenDirection * (root.dockH + root.stripHeight + 4)
                return root.topEdge ? root.barOffset + root.stripHeight + shift : parent.height - root.barOffset - root.stripHeight - root.dockH + shift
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
        scale: root.revealed ? 1 : 0.96

        HoverHandler {
            id: dockHover
            onHoveredChanged: {
                if (hovered) root.cancelHide()
                else root.scheduleHide()
            }
        }

        Behavior on x { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionEnter } }
        Behavior on scale { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

        // Reserve stable space at both ends only if the un-guttered pin
        // strip would already overflow. The indicator cannot cover a pin,
        // change its hitbox, or cause a scroll/relayout feedback loop.
        readonly property real longExtent: root.vertical ? height : width
        readonly property real pinsExtent: root.vertical ? dockRow.implicitHeight : dockRow.implicitWidth
        readonly property bool needsScroll: pinsExtent > Math.max(0, longExtent - 2 * root.dockPadding) + 0.5
        readonly property real cueGutter: needsScroll ? Math.max(0, Math.min(
            Math.round(root.iconCellSize * 0.28),
            Math.floor((longExtent - 2 * root.dockPadding - root.iconCellSize) / 2))) : 0

        Flickable {
            id: pinsView
            anchors.fill: parent
            anchors.topMargin: root.dockPadding + (root.vertical ? dockSurface.cueGutter : 0)
            anchors.bottomMargin: anchors.topMargin
            anchors.leftMargin: root.dockPadding + (root.vertical ? 0 : dockSurface.cueGutter)
            anchors.rightMargin: anchors.leftMargin
            contentWidth: Math.max(width, dockRow.implicitWidth)
            contentHeight: Math.max(height, dockRow.implicitHeight)
            readonly property bool crowded: root.vertical ? contentHeight > height : contentWidth > width
            readonly property real offset: root.vertical ? contentY : contentX
            readonly property real maxOffset: Math.max(0, root.vertical ? contentHeight - height : contentWidth - width)
            readonly property bool hasPrevious: crowded && offset > 0.5
            readonly property bool hasNext: crowded && offset < maxOffset - 0.5
            interactive: crowded
            clip: crowded
            flickableDirection: root.vertical ? Flickable.VerticalFlick : Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
        }

        // A lightweight, purely visual cue in a dedicated margin. It
        // follows the scroll position, but deliberately does not own hover,
        // clicks, or drag input (including during reveal/hide).
        component ScrollCue: Item {
            id: cue
            required property bool leading
            width: root.vertical ? pinsView.width : dockSurface.cueGutter
            height: root.vertical ? dockSurface.cueGutter : pinsView.height
            x: root.vertical ? pinsView.x : (leading ? pinsView.x - width : pinsView.x + pinsView.width)
            y: root.vertical ? (leading ? pinsView.y - height : pinsView.y + pinsView.height) : pinsView.y
            visible: dockSurface.cueGutter >= 8 && (leading ? pinsView.hasPrevious : pinsView.hasNext)
            enabled: false
            Accessible.ignored: true
            Rectangle {
                id: cueBacking
                anchors.centerIn: parent
                width: root.vertical ? Math.min(parent.width, 24) : parent.width
                height: root.vertical ? parent.height : Math.min(parent.height, 24)
                radius: Math.min(width, height) / 2
                color: Theme.barSurfaceTint(Theme.glassCardHover)
            }
            Text {
                anchors.centerIn: parent
                text: cue.leading ? "‹" : "›"
                rotation: root.vertical ? 90 : 0
                color: Theme.readableInk(Theme.fgMuted, cueBacking.color)
                font.family: FontConfig.family
                font.pixelSize: Math.min(20, Math.max(12, Math.round(dockSurface.cueGutter + 3)))
                font.weight: Font.DemiBold
            }
        }
        ScrollCue { id: previousCue; leading: true }
        ScrollCue { id: nextCue; leading: false }

        // Ordinary mouse wheels only produce vertical deltas, even over a
        // horizontal dock. Touchpads can provide pixel deltas in either axis.
        MouseArea {
            anchors.fill: parent
            enabled: pinsView.crowded
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                const axis = p => root.vertical ? (p.y || p.x) : (p.x || p.y)
                const delta = axis(wheel.pixelDelta) || axis(wheel.angleDelta) / 120 * (root.iconCellSize + root.iconGap)
                if (!delta) { wheel.accepted = false; return }
                pinsView.cancelFlick()
                if (root.vertical) {
                    pinsView.contentY = Math.max(0, Math.min(pinsView.contentHeight - pinsView.height, pinsView.contentY - delta))
                } else {
                    pinsView.contentX = Math.max(0, Math.min(pinsView.contentWidth - pinsView.width, pinsView.contentX - delta))
                }
            }
        }
        GridLayout {
            id: dockRow
            parent: pinsView.contentItem
            anchors.centerIn: parent
            columns: root.vertical ? 1 : Math.max(1, dockIcons.count)
            rows: root.vertical ? Math.max(1, dockIcons.count) : 1
            flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
            rowSpacing: root.iconGap
            columnSpacing: root.iconGap

            Repeater {
                id: dockIcons
                model: root.launcherOnly ? [{id: "", icon: ""}] : DockConfig.resolvedPins

                delegate: Item {
                    id: iconDelegate
                    required property var modelData
                    required property int index
                    property var entry: modelData
                    property bool dragged: false
                    readonly property bool hovered: iconMouse.containsMouse
                    z: iconMouse.drag.active ? 2 : 0
                    opacity: iconMouse.drag.active ? 0.8 : 1
                    property string iconName: String(entry.icon || "")
                    property string iconSource: {
                        if (iconName === "") return ""
                        if (iconName.indexOf("/") !== -1 || iconName.indexOf("file://") === 0)
                            return iconName.indexOf("file://") === 0 ? iconName : ("file://" + iconName)
                        return Quickshell.iconPath(iconName, "application-x-executable")
                    }
                    property string normalizedId: DockConfig.canonicalPin(entry.id)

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
                        scale: iconDelegate.hovered && !iconMouse.drag.active ? 1.14 : 1.0
                        transformOrigin: Item.Center
                        Behavior on scale { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic } }

                        IconImage {
                            id: dockIcon
                            anchors.fill: parent
                            source: iconDelegate.iconSource
                            visible: iconDelegate.iconSource !== "" && status !== Image.Error
                            asynchronous: true
                            mipmap: true
                            smooth: true
                        }

                        Grid {
                            anchors.centerIn: parent
                            columns: 3
                            spacing: Math.max(2, Math.round(root.iconCellSize / 12))
                            Repeater {
                                model: root.launcherOnly ? 9 : 0
                                Rectangle {
                                    width: Math.round(root.iconCellSize / 7)
                                    height: width
                                    radius: width / 2
                                    color: Theme.fg
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !root.launcherOnly && (iconDelegate.iconSource === "" || dockIcon.status === Image.Error)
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
                        visible: !!root.runningIds[iconDelegate.normalizedId]
                    }

                    MouseArea {
                        id: iconMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        // A pin drag reorders it; viewport motion must not steal it.
                        preventStealing: !root.launcherOnly
                        drag.target: root.launcherOnly ? null : iconDelegate
                        drag.axis: root.vertical ? Drag.YAxis : Drag.XAxis
                        drag.threshold: 8
                        drag.onActiveChanged: {
                            root.dragging = drag.active
                            if (drag.active) {
                                iconDelegate.dragged = true
                                root.cancelHide()
                            }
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
                            if (wasDragged && target !== sourceIndex) {
                                DockConfig.movePinnedApp(sourceIndex, target)
                            } else {
                                if (root.vertical) iconDelegate.y = sourceIndex * step
                                else iconDelegate.x = sourceIndex * step
                            }
                            root.dragging = false
                            if (!root.hovered) root.scheduleHide()
                        }
                        onCanceled: {
                            root.dragging = false
                            if (root.vertical) iconDelegate.y = iconDelegate.index * (root.iconCellSize + root.iconGap)
                            else iconDelegate.x = iconDelegate.index * (root.iconCellSize + root.iconGap)
                            root.syncHover()
                        }
                        onClicked: mouse => {
                            if (!iconDelegate.dragged)
                                root.activate(iconDelegate.entry, mouse.button === Qt.MiddleButton)
                        }
                    }
                }
            }
        }
    }
}
