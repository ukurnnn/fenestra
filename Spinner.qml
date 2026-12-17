import QtQuick
import QtQuick.Shapes
import "."

// Маленький кружок-индикатор: вращающаяся дуга + иконка модуля внутри.
// Используется как «уменьшенный» вид модулей бара.
Item {
    id: root

    property real size: 18
    property color color: Theme.accent
    property color trackColor: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.18)
    property real strokeWidth: Math.max(2, Math.round(root.size * 0.14))
    property bool running: true
    property string icon: ""
    property real iconSize: Math.round(root.size * 0.6)

    implicitWidth: root.size
    implicitHeight: root.size

    Shape {
        id: ring
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        // Вращается только дуга — иконка в центре остаётся неподвижной.
        RotationAnimator on rotation {
            running: root.running && root.visible
            from: 0
            to: 360
            duration: 950
            loops: Animation.Infinite
        }

        ShapePath {
            strokeWidth: root.strokeWidth
            strokeColor: root.trackColor
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.width / 2 - root.strokeWidth / 2
                radiusY: ring.height / 2 - root.strokeWidth / 2
                startAngle: 0
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeWidth: root.strokeWidth
            strokeColor: root.color
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: ring.width / 2 - root.strokeWidth / 2
                radiusY: ring.height / 2 - root.strokeWidth / 2
                startAngle: 0
                sweepAngle: 280
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.icon !== ""
        text: root.icon
        color: Theme.fg
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: root.iconSize
    }
}
