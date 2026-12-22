import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Math.max(120, Math.ceil(pill.height) + 60)
    color: "transparent"
    // Keep the layer mapped until the final faded frame. A new event can
    // reverse an in-flight exit without remapping a transparent surface.
    visible: showing || reveal.progress > 0
    exclusiveZone: 0
    mask: Region {} // Feedback only; never intercept a click through the pill.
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

    PopupReveal { id: reveal; shown: root.showing; animateExit: true }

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
        anchors.bottomMargin: 30 + 30 * reveal.progress
        width: Math.min(Math.max(1, root.width - 16), Math.max(240, osdContent.implicitWidth + 32))
        height: osdContent.implicitHeight + 20
        radius: Theme.popupRadius
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        animateColor: true
        opacity: reveal.progress
        scale: 0.96 + 0.04 * reveal.progress

        ColumnLayout {
            id: osdContent
            anchors.centerIn: parent
            width: Math.max(1, parent.width - 32)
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
                    textFormat: Text.PlainText
                    text: root.label
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((13) * FontConfig.scale)
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.maximumWidth: Math.max(1, Math.min(260, root.width - 100))
                }
            }

            Rectangle {
                visible: root.value >= 0
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.max(1, Math.min(220, root.width - 48))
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
                    Behavior on width { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } }
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                }
            }
        }
    }
}
