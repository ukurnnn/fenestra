import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 120
    color: "transparent"
    visible: showing
    exclusiveZone: 0
    mask: Region { item: pill }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? pill : null; radius: pill.radius }
    }

    property bool showing: false
    property string icon: ""
    property string label: ""
    property real value: -1
    property real maxValue: 100
    property bool muted: false

    function showOsd(opts) {
        if (!opts) return
        root.icon = opts.icon || ""
        root.label = opts.label || ""
        root.value = (opts.value !== undefined) ? Number(opts.value) : -1
        root.maxValue = (opts.maxValue !== undefined) ? Number(opts.maxValue) : 100
        root.muted = opts.muted === true
        root.showing = true
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: 1600
        repeat: false
        onTriggered: root.showing = false
    }

    GlassSurface {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.showing ? 60 : 30
        width: Math.max(240, osdContent.implicitWidth + 32)
        height: osdContent.implicitHeight + 20
        radius: 16
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        animateColor: true
        opacity: root.showing ? 1 : 0
        scale: Theme.reducedMotion ? 1 : (root.showing ? 1 : 0.96)

        Behavior on anchors.bottomMargin { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFade } }
        Behavior on scale { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

        ColumnLayout {
            id: osdContent
            anchors.centerIn: parent
            width: Math.max(200, implicitWidth)
            spacing: 8

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 10

                Text {
                    text: root.icon
                    color: root.muted ? Theme.red : (Theme.mediaAccentActive ? Theme.mediaAccent : Theme.accent)
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((18) * FontConfig.scale)}

                Text {
                    text: root.label
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((13) * FontConfig.scale)
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.maximumWidth: 260
                }
            }

            Rectangle {
                visible: root.value >= 0
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 220
                Layout.preferredHeight: 6
                radius: 3
                color: Theme.chipFillHover

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height
                    radius: 3
                    width: parent.width * Math.max(0, Math.min(1, root.maxValue > 0 ? root.value / root.maxValue : 0))
                    color: root.muted ? Theme.red : (Theme.mediaAccentActive ? Theme.mediaAccent : Theme.accent)
                    Behavior on width { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutQuad } }
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                }
            }
        }
    }
}
