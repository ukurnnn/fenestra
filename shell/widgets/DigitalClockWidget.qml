import QtQuick
import Quickshell
import ".."

Item {
    id: root
    implicitWidth: 176
    implicitHeight: 112
    property bool showSeconds: true

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    Column {
        anchors.centerIn: parent
        spacing: 5

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, root.showSeconds ? "HH:mm:ss" : "HH:mm")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((22) * FontConfig.scale)
            font.bold: true
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.dateShort(clock.date)
            color: Theme.fgMuted
            font.family: FontConfig.family
            font.pixelSize: Math.round((11) * FontConfig.scale)}
    }
}
