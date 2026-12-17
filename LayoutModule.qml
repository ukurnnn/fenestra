import QtQuick
import Quickshell

Item {
    id: root
    implicitWidth: contentRow.implicitWidth + 8
    implicitHeight: 24

    // Раскладка приходит из NiriService (event-stream), поллинг не нужен
    readonly property string currentLayout: NiriService.keyboardLayoutIdx === 0 ? "EN" : "RU"

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "󰌌"
            color: Theme.accent
            font.family: FontConfig.family
            font.pixelSize: Math.round((14) * FontConfig.scale)}

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.currentLayout
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)
            font.bold: true
        }
    }
}
