pragma ComponentBehavior: Bound
import QtQuick
import ".."

// Static specimen of shell chrome rendered over the chosen wallpaper.
// It has no live application state and takes only verified preview colors.
Item {
    id: sample
    required property var palette
    property bool compact: width < 220
    readonly property color ink: palette.fg
    readonly property color accent: palette.accent
    readonly property color surface: palette.surface
    readonly property real unit: Math.max(0.65, Math.min(1.05, width / 330))
    Accessible.role: Accessible.Graphic
    Accessible.name: I18n.t("Образец рабочего стола в новых цветах", "Desktop specimen in the new colors")

    Rectangle {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: 7 * sample.unit
        width: parent.width * 0.88
        height: 18 * sample.unit
        radius: height / 2
        color: sample.surface
        Row {
            anchors.left: parent.left
            anchors.leftMargin: 7 * sample.unit
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3 * sample.unit
            Repeater {
                model: 3
                delegate: Rectangle {
                    required property int index
                    width: index === 0 ? 14 * sample.unit : 5 * sample.unit
                    height: 5 * sample.unit
                    radius: height / 2
                    color: index === 0 ? sample.accent : sample.ink
                    opacity: index === 0 ? 1 : 0.58
                }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.14; height: 5 * sample.unit
            radius: height / 2
            color: sample.ink
            opacity: 0.65
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 7 * sample.unit
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3 * sample.unit
            Repeater {
                model: 3
                delegate: Rectangle {
                    width: 5 * sample.unit; height: width
                    radius: width / 2
                    color: sample.ink
                    opacity: 0.75
                }
            }
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 12 * sample.unit
        y: 33 * sample.unit
        width: parent.width * (sample.compact ? 0.34 : 0.28)
        height: Math.min(68 * sample.unit, parent.height * 0.46)
        radius: 8 * sample.unit
        color: sample.surface
        border.color: sample.palette.surface1 || sample.palette.bg
        border.width: 1
        Column {
            anchors.fill: parent
            anchors.margins: 7 * sample.unit
            spacing: 6 * sample.unit
            Rectangle {
                width: parent.width * 0.58
                height: 4 * sample.unit
                radius: height / 2
                color: sample.ink
                opacity: 0.8
            }
            Row {
                width: parent.width
                spacing: 4 * sample.unit
                Repeater {
                    model: 2
                    delegate: Rectangle {
                        required property int index
                        width: (parent.width - 4 * sample.unit) / 2
                        height: 11 * sample.unit
                        radius: height / 2
                        color: index === 0 ? sample.accent : sample.palette.surface1 || sample.palette.bg
                    }
                }
            }
            Rectangle {
                width: parent.width; height: 5 * sample.unit
                radius: height / 2
                color: sample.palette.surface1 || sample.palette.bg
                Rectangle {
                    width: parent.width * 0.62; height: parent.height
                    radius: parent.radius
                    color: sample.accent
                }
            }
        }
    }
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottomMargin: 7 * sample.unit
        width: Math.min(parent.width * 0.42, 116 * sample.unit)
        height: 19 * sample.unit
        radius: 8 * sample.unit
        color: sample.surface
        Row {
            anchors.centerIn: parent
            spacing: 5 * sample.unit
            Repeater {
                model: 4
                delegate: Rectangle {
                    required property int index
                    width: 10 * sample.unit; height: width
                    radius: 3 * sample.unit
                    color: index % 2 === 0 ? sample.accent : sample.palette.accent2 || sample.ink
                }
            }
        }
    }
}
