pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland
import "."

PanelWindow {
    id: root

    anchors { bottom: true; left: true; right: true }
    property int stripHeight: 16
    implicitHeight: stripHeight * 2 + DockConfig.iconSize + 16
    color: "transparent"
    visible: DockConfig.resolvedPins.length > 0
    exclusiveZone: 0
    WlrLayershell.namespace: "quickshell-dock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        Region { item: stripMouse }
        Region { item: dockMouse }
        Region { item: dockSurface }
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
    readonly property bool hovered: stripMouse.containsMouse || dockMouse.containsMouse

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
        onTriggered: if (!root.dragging) root.revealed = false
    }

    onVisibleChanged: if (!visible) root.revealed = false

    // Qt sends `entered` to the new MouseArea before `exited` to the old one,
    // so both handlers defer the decision until the hover state has settled.
    MouseArea {
        id: stripMouse
        anchors.bottom: parent.bottom
        height: root.stripHeight
        width: parent.width
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: Qt.callLater(root.syncHover)
        onExited: Qt.callLater(root.syncHover)
    }

    MouseArea {
        id: dockMouse
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: dockRow.implicitWidth + 32
        height: dockSurface.height + root.stripHeight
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
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.revealed ? root.stripHeight : -dockSurface.height - 4
        width: dockRow.implicitWidth + 32
        height: DockConfig.iconSize + 16
        radius: 16
        base: Theme.glassPanel
        edge: Theme.glassBorder
        borderWidth: 1
        elevated: true
        highlight: true
        sheen: false
        opacity: root.revealed ? 1 : 0
        scale: root.revealed ? 1 : 0.96

        Behavior on anchors.bottomMargin { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        Row {
            id: dockRow
            anchors.centerIn: parent
            spacing: 4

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

                    width: DockConfig.iconSize
                    height: DockConfig.iconSize

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: iconDelegate.hovered ? Theme.glassCardHover : "transparent"
                    }

                    Item {
                        width: parent.width - 8
                        height: parent.height - 8
                        anchors.centerIn: parent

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
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: Math.max(12, DockConfig.iconSize / 2)
                        }
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        width: 4
                        height: 4
                        radius: 2
                        color: Theme.accent
                        visible: root.runningIds[iconDelegate.normalizedId] === true
                    }

                    MouseArea {
                        id: iconMouse
                        anchors.fill: parent
                        hoverEnabled: false
                        drag.target: iconDelegate
                        drag.axis: Drag.XAxis
                        drag.threshold: 8
                        drag.onActiveChanged: {
                            root.dragging = drag.active
                            if (drag.active) root.cancelHide()
                        }
                        onPressed: iconDelegate.dragged = false
                        onPositionChanged: if (drag.active) iconDelegate.dragged = true
                        onReleased: {
                            var step = DockConfig.iconSize + dockRow.spacing
                            var target = Math.round(iconDelegate.x / step)
                            if (target < 0) target = 0
                            if (target > dockIcons.count - 1) target = dockIcons.count - 1
                            var sourceIndex = iconDelegate.index
                            var wasDragged = iconDelegate.dragged
                            iconDelegate.dragged = false
                            if (wasDragged && target !== sourceIndex) {
                                DockConfig.movePinnedApp(sourceIndex, target)
                                dockRow.forceLayout()
                            } else {
                                iconDelegate.x = sourceIndex * step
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
