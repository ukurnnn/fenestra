pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import ".."

// A real button keeps keyboard/AT activation and the full hit area in sync.
Button {
    id: button
    property color ink: Theme.fgMuted
    property color hoverInk: Theme.accent
    property string accessibleLabel: text

    implicitWidth: Math.max(32, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(32, implicitContentHeight + topPadding + bottomPadding)
    horizontalPadding: 6
    verticalPadding: 3
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    font.family: FontConfig.family
    font.pixelSize: Math.round(11 * FontConfig.scale)
    Accessible.name: accessibleLabel
    contentItem: Text {
        text: button.text
        font: button.font
        textFormat: Text.PlainText
        color: button.hovered || button.visualFocus ? button.hoverInk : button.ink
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        Accessible.ignored: true
    }
    background: Rectangle {
        radius: Math.min(8, height / 2)
        color: button.down || button.hovered ? Theme.chipFillHover : "transparent"
        border.width: button.visualFocus ? Theme.focusWidth : 0
        border.color: Theme.controlFocusInk(color, Theme.fg)
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
