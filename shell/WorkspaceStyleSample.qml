pragma ComponentBehavior: Bound
import QtQuick

// The picker renders actual indicators with demonstration states; no Niri state or focus changes.
Rectangle {
    id: sample
    required property string variant
    implicitWidth: Math.ceil(strip.implicitWidth * strip.scale) + 10
    implicitHeight: Math.ceil(strip.implicitHeight * strip.scale) + 5
    // Reproduce the bar's local backdrop even on a selected light tile. In
    // particular, theme-coloured numerals must not sit directly on accent.
    radius: height / 2
    color: Theme.bg
    border.width: 1
    border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.18)
    Row {
        id: strip
        anchors.centerIn: parent
        scale: 0.78
        spacing: 2
        Repeater {
            model: 3
            WorkspaceIndicator {
                required property int index
                workspaceIndex: index + 1
                current: index === 1
                occupied: index !== 2
                urgent: false
                interactive: false
                variant: sample.variant
                edge: "top"
            }
        }
    }
}
