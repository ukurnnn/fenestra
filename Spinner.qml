import QtQuick
import QtQuick.Shapes
import "."

// Маленький вращающийся кружок-индикатор: дуга крутится по кругу.
// Используется как «уменьшенный» вид модулей бара.
Item {
    id: root

    property real size: 18
    property color color: Theme.accent
    property color trackColor: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.18)
    property real strokeWidth: Math.max(2, Math.round(root.size * 0.14))
    property bool running: true

    implicitWidth: root.size
    implicitHeight: root.size

    Shape {
        id: ring
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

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

    RotationAnimator on rotation {
        running: root.running && root.visible
        from: 0
        to: 360
        duration: 950
        loops: Animation.Infinite
    }
}
