import QtQuick

// Компактный индикатор записи экрана. Появляется в баре только во время
// записи; клик останавливает запись и сохраняет файл.
Item {
    id: root
    visible: ScreenshotService.recording
    implicitWidth: visible ? row.implicitWidth : 0
    implicitHeight: 24

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5

        Rectangle {
            width: 8
            height: 8
            radius: 4
            color: Theme.red
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "REC"
            color: hoverArea.containsMouse ? Theme.red : Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)
            font.bold: true
            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
        }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ScreenshotService.stopRecording()
    }
}
