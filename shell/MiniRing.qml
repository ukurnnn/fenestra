import QtQuick
import QtQuick.Shapes
import "."

// Мини-гейдж модуля: кольцевая шкала, привязанная к реальному значению.
// Внешнее кольцо — основной показатель, внутреннее (если задано) — второй.
// В центре — иконка модуля. Значения анимируются, дуги плавно растут/убывают.
Item {
    id: root

    property real size: 26
    property string icon: ""
    property real value: 0            // 0..1 — внешнее кольцо
    property real value2: -1          // 0..1 — внутреннее кольцо; <0 = нет
    property color color: Theme.accent
    property color color2: Theme.accent2
    property color trackColor: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.18)
    property color iconColor: Theme.fg

    property real shownValue: value
    property real shownValue2: value2
    Behavior on shownValue { enabled: root.visible && Theme.motionEnabled; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
    Behavior on shownValue2 { enabled: root.visible && Theme.motionEnabled; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }

    readonly property bool hasInner: root.value2 >= 0
    readonly property real sOuter: root.hasInner ? Math.max(2, Math.round(root.size * 0.11))
                                                 : Math.max(2.5, Math.round(root.size * 0.14))
    readonly property real sInner: Math.max(1.5, Math.round(root.size * 0.085))
    readonly property real gap: Math.max(2, Math.round(root.size * 0.08))
    readonly property real rOuter: root.size / 2 - root.sOuter / 2
    readonly property real rInner: root.rOuter - root.sOuter / 2 - root.gap - root.sInner / 2
    readonly property real c: root.size / 2

    readonly property real iconSize: Math.round(root.size * (root.hasInner ? 0.4 : 0.54))

    implicitWidth: root.size
    implicitHeight: root.size

    signal clicked()

    readonly property bool hovered: ringMouse.containsMouse
    scale: !Theme.motionEnabled ? 1 : ringMouse.pressed ? 1 - 0.05 * Theme.motionIntensity
        : root.hovered ? 1 + 0.08 * Theme.motionIntensity : 1
    Behavior on scale { enabled: Theme.motionEnabled; NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutCubic } }

    MouseArea {
        id: ringMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    // Внешнее кольцо
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: root.sOuter
            strokeColor: root.trackColor
            fillColor: "transparent"
            PathAngleArc {
                centerX: root.c; centerY: root.c
                radiusX: root.rOuter; radiusY: root.rOuter
                startAngle: 0; sweepAngle: 360
            }
        }

        ShapePath {
            strokeWidth: root.sOuter
            strokeColor: root.color
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.c; centerY: root.c
                radiusX: root.rOuter; radiusY: root.rOuter
                startAngle: 90; sweepAngle: -360 * Math.max(0, Math.min(1, root.shownValue))
            }
        }
    }

    // Внутреннее кольцо (второй показатель)
    Shape {
        anchors.fill: parent
        visible: root.hasInner
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: root.sInner
            strokeColor: root.trackColor
            fillColor: "transparent"
            PathAngleArc {
                centerX: root.c; centerY: root.c
                radiusX: root.rInner; radiusY: root.rInner
                startAngle: 0; sweepAngle: 360
            }
        }

        ShapePath {
            strokeWidth: root.sInner
            strokeColor: root.color2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.c; centerY: root.c
                radiusX: root.rInner; radiusY: root.rInner
                startAngle: 90; sweepAngle: -360 * Math.max(0, Math.min(1, root.shownValue2))
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.icon !== ""
        text: root.icon
        color: root.hovered ? Theme.yellow : root.iconColor
        font.family: FontConfig.family
        font.pixelSize: Math.round((root.iconSize) * FontConfig.scale)}
}
