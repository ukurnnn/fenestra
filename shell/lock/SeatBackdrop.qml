pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes

// Opaque even before the first frame of the form. No desktop texture or blur.
Rectangle {
    id: scene
    required property color base
    required property color accent
    required property string style
    color: Qt.rgba(base.r, base.g, base.b, 1)
    clip: true
    readonly property bool glass: style === "glass"
    function tint(amount) { return Qt.tint(color, Qt.rgba(accent.r, accent.g, accent.b, amount)) }

    // Static folds at the edges leave the clock on a quiet background.
    Shape {
        id: folds
        anchors.fill: parent
        visible: scene.style !== "classic"
        readonly property real w: width
        readonly property real h: height
        ShapePath {
            strokeWidth: 1
            strokeColor: scene.tint(scene.glass ? 0.38 : 0.14)
            fillGradient: LinearGradient {
                x1: 0; y1: folds.h; x2: folds.w * 0.7; y2: folds.h * 0.6
                GradientStop { position: 0; color: scene.tint(scene.glass ? 0.32 : 0.16) }
                GradientStop { position: 1; color: scene.tint(0.01) }
            }
            startX: -2; startY: folds.h * 0.72
            PathCubic {
                control1X: folds.w * 0.34; control1Y: folds.h * 0.52
                control2X: folds.w * 0.43; control2Y: folds.h * 1.07
                x: folds.w * 0.95; y: folds.h + 2
            }
            PathLine { x: -2; y: folds.h + 2 }
        }
        ShapePath {
            strokeWidth: 1
            strokeColor: scene.tint(scene.glass ? 0.28 : 0.08)
            fillGradient: LinearGradient {
                x1: folds.w * 0.6; y1: folds.h * 0.2; x2: folds.w; y2: folds.h
                GradientStop { position: 0; color: scene.tint(0.02) }
                GradientStop { position: 1; color: scene.tint(scene.glass ? 0.25 : 0.12) }
            }
            startX: folds.w * 0.4; startY: -2
            PathCubic {
                control1X: folds.w * 0.68; control1Y: folds.h * 0.22
                control2X: folds.w * 0.48; control2Y: folds.h * 0.85
                x: folds.w + 2; y: folds.h * 0.92
            }
            PathLine { x: folds.w + 2; y: -2 }
        }
        ShapePath {
            strokeWidth: 1
            strokeColor: scene.tint(scene.glass ? 0.26 : 0.12)
            fillColor: "transparent"
            startX: folds.w * 0.08; startY: folds.h + 2
            PathCubic {
                control1X: folds.w * 0.29; control1Y: folds.h * 0.72
                control2X: folds.w * 0.60; control2Y: folds.h * 0.88
                x: folds.w * 0.80; y: -2
            }
        }
    }
}
