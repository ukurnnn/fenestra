import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root
    implicitWidth: 112
    implicitHeight: 112

    property string glyph: "󰍛"
    property string detail: ""
    property real value: 0
    property bool animationsEnabled: true

    readonly property real ringRadius: Math.min(root.width, root.height) / 2 - 8

    property real displayValue: value
    Behavior on displayValue {
        enabled: root.animationsEnabled && root.visible
        NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
    }
    readonly property real shownValue: Math.max(0, Math.min(100, root.displayValue))
    readonly property color valueColor: root.shownValue > 80 ? Theme.red
                                       : root.shownValue > 50 ? Theme.yellow
                                       : Theme.accent

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 7
            strokeColor: Theme.surface1
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.ringRadius
                radiusY: root.ringRadius
                startAngle: 0
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeWidth: root.shownValue > 0.01 ? 7 : 0
            strokeColor: root.valueColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            Behavior on strokeColor { ColorAnimation { duration: 260; easing.type: Easing.OutCubic } }

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.ringRadius
                radiusY: root.ringRadius
                startAngle: -90
                sweepAngle: root.shownValue * 3.6
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 1

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.glyph
            color: root.valueColor
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 14
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Math.round(root.shownValue) + "%"
            color: Theme.fg
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18
            font.bold: true
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.detail
            visible: root.detail !== ""
            color: Theme.fgMuted
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 9
        }
    }
}
