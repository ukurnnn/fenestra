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
    property var history: []
    property int capacity: SystemStats.historyLimit
    implicitWidth: 158 * FontConfig.scale
    implicitHeight: readout.implicitHeight + 42 * FontConfig.scale

    Parts.DesktopMetricReadout {
        id: readout
        anchors.left: parent.left
        anchors.right: parent.right
        label: root.label
        detail: root.detail
        value: root.value
        readingFill: root.readingFill
        accent: root.accent
    }

    Item {
        id: plot
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 34 * FontConfig.scale
        readonly property real inset: 3 * FontConfig.scale
        // A sample always occupies one slot in the same 0–100% window. A
        // fresh or empty history is not stretched to impersonate a full trace.
        readonly property var points: {
            const out = [], samples = root.history || []
            const slots = Math.max(2, root.capacity), count = Math.min(slots, samples.length)
            for (let i = 0; i < count; ++i) {
                const v = samples[samples.length - count + i]
                if (!Number.isFinite(v)) continue
                const x = inset + (slots - count + i) * (width - 2 * inset) / (slots - 1)
                const y = inset + (1 - Math.max(0, Math.min(100, v)) / 100) * (height - 2 * inset)
                out.push(Qt.point(x, y))
            }
            return out
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
            height: 1
            color: Theme.glassTint(Theme.readableInk(Theme.fg, root.readingFill), 0.14)
        }
        Shape {
            anchors.fill: parent
            visible: plot.points.length > 1
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: root.chartInk
                strokeWidth: 1.8 * FontConfig.scale
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap
                PathPolyline { path: plot.points }
            }
        }
        Rectangle {
            readonly property point last: plot.points.length ? plot.points[plot.points.length - 1] : Qt.point(0, 0)
            visible: plot.points.length > 0
            width: 4.5 * FontConfig.scale; height: width; radius: width / 2
            x: last.x - width / 2; y: last.y - height / 2
            color: root.chartInk
        }
    }
}
