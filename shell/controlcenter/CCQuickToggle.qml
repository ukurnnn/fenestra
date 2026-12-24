pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."

// The persistent settings shortcuts are deliberately denser than page tiles.
// At narrow widths the whole control remains clickable, with icon + tooltip.
Rectangle {
    id: tile
    property string icon: ""
    property string text: ""
    property string fullLabel: text
    property bool active: false
    property bool checkable: true
    readonly property color ink: Theme.tileInk(active, mouse.containsMouse, false, color)
    signal clicked()
    Accessible.role: Accessible.Button
    Accessible.name: fullLabel
    Accessible.checkable: checkable
    Accessible.checked: checkable && active
    Accessible.onPressAction: if (tile.enabled) tile.clicked()
    radius: Theme.materialActive && active ? height / 2 : Math.min(Theme.tileRadius, height / 2)
    color: Theme.tileFill(active, mouse.containsMouse)
    border.width: Theme.materialActive ? 0 : 1
    border.color: active ? Theme.accent : Theme.chipFillHover
    opacity: enabled ? 1 : Theme.disabledOpacity
    Behavior on color { enabled: Theme.motionEnabled && !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }
    MaterialPress { surface: tile; input: mouse; ink: tile.ink }

    Row {
        id: labels
        anchors.centerIn: parent
        spacing: 5
        Text {
            id: glyph
            anchors.verticalCenter: parent.verticalCenter
            text: tile.icon
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round(16 * FontConfig.scale)
        }
        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            visible: implicitWidth + glyph.implicitWidth + labels.spacing + 12 <= tile.width
            text: tile.text
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round(11 * FontConfig.scale)
        }
    }

    ToolTip.visible: mouse.containsMouse && tile.enabled
    ToolTip.delay: 600
    ToolTip.text: fullLabel + (checkable ? (active ? I18n.t(": включено", ": on") : I18n.t(": выключено", ": off")) : "")

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
