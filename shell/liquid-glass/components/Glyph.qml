import QtQuick
import QtQuick.Shapes

// Local 100 × 100 vector paths keep the preview independent of icon fonts.
Item {
    id: icon
    required property int kind
    property real playState: 0
    property real heartState: 0
    property real press: 0
    readonly property string nextPath: "M 6 25 Q 6 15 15 21 L 46 41 Q 49 43 49 39 L 49 25 Q 49 15 58 21 L 94 45 Q 101 50 94 55 L 58 79 Q 49 85 49 75 L 49 61 Q 49 57 46 59 L 15 79 Q 6 85 6 75 Z"
    readonly property string playPath: "M 20 17 C 20 9 25 6 33 11 L 89 44 Q 99 50 89 56 L 33 89 C 25 94 20 91 20 83 Z"
    readonly property string pausePath: "M 19 18 Q 19 12 25 12 L 36 12 Q 42 12 42 18 L 42 82 Q 42 88 36 88 L 25 88 Q 19 88 19 82 Z M 58 18 Q 58 12 64 12 L 75 12 Q 81 12 81 18 L 81 82 Q 81 88 75 88 L 64 88 Q 58 88 58 82 Z"
    readonly property string heartPath: "M 50 28 C 39 9 10 13 10 37 C 10 54 28 70 46 83 Q 50 86 54 83 C 72 70 90 54 90 37 C 90 13 61 9 50 28 Z"
    scale: (1 - 0.14*press) * (kind === 3 ? 1 + 0.14*Math.sin(Math.PI*heartState) : 1)
    Item {
        width: 100; height: 100
        anchors.centerIn: parent
        scale: icon.width / 100
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            transform: Scale { origin.x: 50; xScale: icon.kind === 0 ? -1 : 1 }
            opacity: icon.kind === 1 ? 1-icon.playState : 1
            ShapePath {
                strokeColor: icon.kind === 3 ? Qt.rgba(1,1-icon.heartState*0.78,1-icon.heartState*0.64,1) : "transparent"
                strokeWidth: icon.kind === 3 ? 8.5 : -1
                joinStyle: ShapePath.RoundJoin
                fillColor: icon.kind === 3 ? Qt.rgba(1,0.22,0.36,icon.heartState) : "#ffffff"
                PathSvg { path: icon.kind === 3 ? icon.heartPath : icon.kind === 1 ? icon.playPath : icon.nextPath }
            }
        }
        Shape {
            anchors.fill: parent
            visible: icon.kind === 1
            opacity: icon.playState
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                strokeWidth: -1
                fillColor: "white"
                PathSvg { path: icon.pausePath }
            }
        }
    }
}
