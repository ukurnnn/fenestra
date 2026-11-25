pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland
import "."

PanelWindow {
    id: dockRoot

    anchors.bottom: true
    width: dockRow.implicitWidth + 32
    height: DockConfig.iconSize + 16
    exclusiveZone: visible ? height : 0
    color: "transparent"
    visible: DockConfig.enabled && DockConfig.pinnedApps.length > 0 && dockApps.length > 0
    WlrLayershell.namespace: "quickshell-dock"

    BackgroundEffect.blurRegion: Region {
        Region {
            item: Theme.glassEnabled && Theme.glassBlur && DockConfig.enabled && dockSurface.visible ? dockSurface : null
            radius: dockSurface.radius
        }
    }

    readonly property var dockApps: {
        var out = []
        var pins = DockConfig.pinnedApps || []
        var all = DockConfig.availableApps || []
        for (var i = 0; i < pins.length; i++) {
            var pin = String(pins[i]).toLowerCase()
            for (var j = 0; j < all.length; j++) {
                if (String(all[j].id || "").toLowerCase() !== pin) continue
                out.push(all[j])
                break
            }
        }
        return out
    }
    property var runningIds: ({})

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
                dockRoot.runningIds = ids
            }
        }
    }

    Timer {
        interval: 10000
        running: dockRoot.visible
        repeat: true
        onTriggered: windowsProc.running = true
    }

    Component.onCompleted: windowsProc.running = true

    GlassSurface {
        id: dockSurface
        anchors.fill: parent
        radius: 16
        base: Theme.glassPanel
        edge: Theme.glassBorder
        borderWidth: 1
        elevated: true
        highlight: true
        sheen: false

        Row {
            id: dockRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: dockRoot.dockApps

                delegate: Item {
                    id: iconDelegate
                    required property var modelData
                    property var entry: modelData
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
                        color: iconMouse.containsMouse ? Theme.glassCardHover : "transparent"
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
                        visible: dockRoot.runningIds[iconDelegate.normalizedId] === true
                    }

                    MouseArea {
                        id: iconMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            try { iconDelegate.entry.execute() } catch (e) {}
                        }
                    }
                }
            }
        }
    }
}
