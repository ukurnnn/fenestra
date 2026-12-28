pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

// Use a transient, input-transparent layer because a tooltip in the bar's
// own content would be cut off by its short Wayland surface.
Item {
    id: hint
    required property bool hovered
    required property string label
    readonly property bool requested: visible && hovered && !!label && !!BarConfig.placement.screen
    onRequestedChanged: {
        if (requested) delay.restart()
        else { delay.stop(); layer.active = false }
    }
    Timer { id: delay; interval: 650; onTriggered: layer.active = hint.requested }
    LazyLoader {
        id: layer
        PanelWindow {
            id: tip
            screen: BarConfig.placement.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "quickshell-hint"
            readonly property string edge: BarConfig.effectivePosition
            readonly property bool vertical: BarConfig.vertical
            readonly property int inset: BarConfig.panelThickness + 6
            anchors {
                top: tip.vertical || tip.edge === "top"
                bottom: tip.vertical || tip.edge === "bottom"
                left: !tip.vertical || tip.edge === "left"
                right: !tip.vertical || tip.edge === "right"
            }
            implicitHeight: vertical ? 0 : bubble.height + inset
            implicitWidth: vertical ? bubble.width + inset : 0
            Rectangle {
                id: bubble
                readonly property var trigger: hint.parent
                readonly property point pos: trigger.mapToItem(null, trigger.width / 2, trigger.height / 2)
                width: Math.min(tip.screen?.width ?? 320, 340 * FontConfig.scale, caption.implicitWidth + 24)
                height: caption.implicitHeight + 14
                x: tip.vertical ? (tip.edge === "left" ? tip.inset : 0)
                    : Math.max(0, Math.min(tip.width-width, pos.x-width/2))
                y: !tip.vertical ? (tip.edge === "top" ? tip.inset : 0)
                    : Math.max(0, Math.min(tip.height-height, pos.y-height/2))
                color: Theme.bg
                radius: Math.min(Theme.tileRadius, height/2)
                border.color: Theme.glassBorderStrong
                Text {
                    id: caption
                    anchors.centerIn: parent
                    width: parent.width - 24
                    text: hint.label
                    textFormat: Text.PlainText
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(12 * FontConfig.scale)
                    color: Theme.fg
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
