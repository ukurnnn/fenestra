import QtQuick
import QtQuick.Shapes
import ".."
import "." as Parts

Item {
    id: root
    property string label: ""
    property string detail: ""
    property real value: -1
    property color accent: Theme.accent
    property color readingFill: Theme.bg
    readonly property color chartInk: Theme.glassEnabled || Theme.materialActive
        ? Theme.readableInk(accent, readingFill) : accent
    property bool animationsEnabled: true
    implicitWidth: 148 * FontConfig.scale
    implicitHeight: readout.implicitHeight

    Parts.DesktopMetricReadout {
        id: readout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        label: root.label
        detail: root.detail
        value: root.value
        readingFill: root.readingFill
        accent: root.accent
    }

    // An open dial alongside the value, not a frame squeezing the value into
    // its centre. Its endpoints always represent 0 and 100 percent.
    Item {
        id: dial
        anchors.right: parent.right
        anchors.verticalCenter: readout.verticalCenter
        width: Math.round(43 * FontConfig.scale)
        height: width
        readonly property real stroke: Math.max(2, 3.5 * FontConfig.scale)
        readonly property real radius: (width - stroke - 2) / 2
        property real progress: Math.max(0, Math.min(1, root.value / 100))
        Behavior on progress {
            enabled: root.animationsEnabled && Theme.motionEnabled && root.visible
            NumberAnimation { duration: Theme.materialMotion ? Theme.materialFast : Theme.motionEnter; easing.type: Easing.OutCubic }
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: dial.stroke
                strokeColor: Theme.glassTint(Theme.materialActive ? root.chartInk : Theme.readableInk(Theme.fg, root.readingFill), 0.19)
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: dial.width / 2; centerY: dial.height / 2
                    radiusX: dial.radius; radiusY: dial.radius
                    startAngle: 135; sweepAngle: 270
                }
            }
            ShapePath {
                strokeWidth: dial.stroke
                strokeColor: dial.progress > 0 && root.value >= 0 ? root.chartInk : "transparent"
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: dial.width / 2; centerY: dial.height / 2
                    radiusX: dial.radius; radiusY: dial.radius
                    startAngle: 135; sweepAngle: 270 * dial.progress
                }
            }
        }
    }
}
