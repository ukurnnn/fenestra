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
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 22
            font.bold: true
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: clock.date.toLocaleDateString(Qt.locale("ru_RU"), "ddd, d MMM")
            color: Theme.fgMuted
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 11
        }
    }
}
