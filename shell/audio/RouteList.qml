pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."
import "../menuparts" as PopupParts

Column {
    id: list
    required property string heading
    required property string kind
    required property var devices
    required property var currentNode
    required property var labelFor
    signal choose(var node)
    spacing: 4
    Text {
        width: parent.width
        text: list.heading + "  ·  " + list.devices.length
        color: Theme.fg
        font.family: FontConfig.family; font.pixelSize: Math.round(12*FontConfig.scale); font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
    Text {
        width: parent.width; visible: !list.devices.length
        text: I18n.t("Нет доступных устройств", "No available devices")
        color: Theme.fgMuted; textFormat: Text.PlainText
        font.family: FontConfig.family; font.pixelSize: Math.round(12*FontConfig.scale)
    }
    Repeater {
        model: list.visible ? list.devices : []
        delegate: Rectangle {
            id: route
            required property var modelData
            required property int index
            readonly property bool selected: modelData === list.currentNode
            width: list.width
            height: Math.max(42*Theme.popupWidthScale,routeBody.implicitHeight+12)
            radius: Math.min(10,Theme.tileRadius)
            color: Theme.tileFill(selected,action.containsMouse)
            RowLayout {
                id: routeBody
                anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 9
                SoundGlyph {
                    Layout.preferredWidth: 17; Layout.preferredHeight: 17
                    kind: route.selected ? "check" : list.kind
                    ink: Theme.tileInk(route.selected,action.containsMouse,false,route.color)
                }
                Text {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: list.labelFor(route.modelData); textFormat: Text.PlainText
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2; elide: Text.ElideRight
                    font.family: FontConfig.family; font.pixelSize: Math.round(12*FontConfig.scale)
                    color: Theme.tileInk(route.selected,action.containsMouse,false,route.color)
                }
                Text {
                    visible: route.selected && route.width >= 250 * Theme.popupWidthScale
                    text: I18n.t("Выбрано", "Selected")
                    font.family: FontConfig.family; font.pixelSize: Math.round(10*FontConfig.scale)
                    color: Theme.tileInk(route.selected,action.containsMouse,true,route.color)
                }
            }
            PopupParts.BarPopupAction {
                id: action
                objectName: "sound-route-" + list.kind + "-" + route.index
                label: list.heading + ": " + list.labelFor(route.modelData) + (route.selected ? I18n.t(", выбрано",", selected") : "")
                onTriggered: list.choose(route.modelData)
            }
        }
    }
}
