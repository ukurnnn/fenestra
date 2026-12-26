pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../audio" as AudioWidgets
import "../../menuparts" as PopupParts

// Level and mute always address the current endpoint. Selection passes the
// original PipeWire node through; display names are never routing keys.
Item {
    id: endpointGroup
    required property string kind
    required property string heading
    required property string routeHeading
    required property var devices
    required property var currentNode
    required property var audio
    required property var labelFor
    required property color accent
    property var focusedItem
    property alias levelControl: level
    property alias routeRepeater: routes
    signal choose(var node)

    readonly property bool offerRoutes: devices.length > 1 || (devices.length === 1 && devices[0] !== currentNode)
    readonly property bool beside: kind !== "volume" && offerRoutes && width >= Math.round(525 * FontConfig.scale)
    implicitHeight: beside ? Math.max(level.height, choices.height)
                           : level.height + (offerRoutes ? choices.height + 5 : 0)

    AudioWidgets.EndpointCard {
        id: level
        objectName: "cc-level-" + endpointGroup.kind
        width: endpointGroup.beside ? Math.round((endpointGroup.width - 10) * .49) : endpointGroup.width
        height: implicitHeight
        kind: endpointGroup.kind; section: parent.heading
        accent: parent.accent; audio: parent.audio
        deviceName: parent.currentNode ? parent.labelFor(parent.currentNode) : ""
        function activate() { if (audio) audio.muted = !audio.muted }
        border.width: parent.focusedItem === level ? Theme.focusWidth : 0
        border.color: Theme.accent
    }

    Column {
        id: choices
        objectName: "cc-routes-" + endpointGroup.kind
        x: endpointGroup.beside ? level.width + 10 : 0
        y: endpointGroup.beside ? 0 : level.height + 5
        width: endpointGroup.beside ? endpointGroup.width - x : endpointGroup.width
        height: implicitHeight
        spacing: 3
        visible: endpointGroup.offerRoutes
        Text {
            width: parent.width
            leftPadding: 8
            topPadding: endpointGroup.beside ? 2 : 0
            bottomPadding: 1
            text: endpointGroup.routeHeading
            color: Theme.fgMuted
            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
            wrapMode: Text.Wrap
        }
        Repeater {
            id: routes
            model: choices.visible ? endpointGroup.devices : []
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool selected: modelData === endpointGroup.currentNode
                readonly property string name: endpointGroup.labelFor(modelData)
                function activate() { if (!selected) endpointGroup.choose(modelData) }
                objectName: "cc-device-" + endpointGroup.kind + "-" + index
                width: choices.width
                height: Math.max(32, routeBody.implicitHeight + 10)
                radius: Math.min(9, Theme.tileRadius)
                color: Theme.tileFill(selected, hit.containsMouse)
                border.color: Theme.accent2
                border.width: endpointGroup.focusedItem === row ? Theme.focusWidth : 0
                RowLayout {
                    id: routeBody
                    anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 9; anchors.rightMargin: 9
                    spacing: 8
                    AudioWidgets.SoundGlyph {
                        Layout.preferredWidth: 18; Layout.preferredHeight: 18
                        kind: row.selected ? "check" : endpointGroup.kind
                        ink: Theme.tileInk(row.selected, hit.containsMouse, false, row.color)
                    }
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: row.name; textFormat: Text.PlainText
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                        font.weight: row.selected ? Font.DemiBold : Font.Normal
                        color: Theme.tileInk(row.selected, hit.containsMouse, false, row.color)
                    }
                }
                PopupParts.BarPopupAction {
                    id: hit
                    label: endpointGroup.heading + ": " + row.name
                    Accessible.role: Accessible.RadioButton
                    Accessible.checkable: true; Accessible.checked: row.selected
                    onTriggered: row.activate()
                }
            }
        }
    }
}
