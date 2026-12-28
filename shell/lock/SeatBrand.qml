pragma ComponentBehavior: Bound
import QtQuick

Row {
    id: brand
    required property color ink
    required property color accent
    required property string family
    property bool compact: false
    spacing: 10
    Grid {
        columns: 2; spacing: 3
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            model: 4
            Rectangle {
                required property int index
                width: 9; height: 9; radius: 2
                color: index === 1 ? brand.ink : brand.accent
            }
        }
    }
    Text {
        visible: !brand.compact
        text: "Fenestra"
        font.family: brand.family; font.pixelSize: 17; font.weight: Font.DemiBold
        color: brand.ink
    }
}
