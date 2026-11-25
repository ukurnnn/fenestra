import QtQuick

Item {
    id: root

    // Public styling API. Consumers may override any of these; geometry and
    // anchors stay with the consumer (no Layout assumptions here).
    property color base: Theme.glassPanel
    property color edge: Theme.glassEdge
    property color innerGlow: Theme.glassInnerGlow
    property real radius: 20
    property int borderWidth: 1
    property bool elevated: true
    property bool highlight: true

    property bool sheen: false
    property bool sheenActive: true
    property int sheenDuration: 8000
    property int sheenPause: 4500
    property real sheenOpacity: 0.55

    // Bar islands opt out; panels/popups opt in to keep the theme color fades.
    property bool animateColor: false

    default property alias content: contentLayer.data

    // 1. Depth shadow. Sits behind the translucent base and peeks out below it.
    Rectangle {
        id: softShadowLayer
        x: 0
        y: 3
        width: parent.width
        height: parent.height
        radius: root.radius + 2
        color: Qt.rgba(0, 0, 0, Theme.glassDepthShadow.a * 0.5)
        visible: root.elevated && Theme.glassEnabled
        z: 0
    }

    Rectangle {
        id: shadowLayer
        x: 0
        y: 8
        width: parent.width
        height: parent.height
        radius: root.radius + 2
        color: Theme.glassDepthShadow
        visible: root.elevated && Theme.glassEnabled
        z: 1
    }

    // 2. Glass base and edge.
    Rectangle {
        id: baseLayer
        anchors.fill: parent
        radius: root.radius
        color: root.base
        border.color: root.edge
        border.width: root.borderWidth
        z: 2

        Behavior on color {
            enabled: root.animateColor
            ColorAnimation { duration: 180 }
        }
        Behavior on border.color {
            enabled: root.animateColor
            ColorAnimation { duration: 180 }
        }
    }

    // 3. Soft top highlight fading into the panel. The glow is only ~20% of the
    // surface height, so its own radius would be clamped and could not follow the
    // base silhouette; a rounded clipping wrapper keeps it inside the corners.
    Rectangle {
        id: glowLayer
        anchors.fill: parent
        radius: root.radius
        clip: true
        color: "transparent"
        z: 3

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Math.min(1, root.borderWidth)
            height: Math.max(0, parent.height * 0.20)
            radius: Math.max(0, root.radius - 1)
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.innerGlow }
                GradientStop { position: 1.0; color: "transparent" }
            }
            opacity: Theme.glassPreset === "obsidian" ? 0.7 : 1.0
            visible: root.highlight && Theme.glassEnabled
        }
    }

    // 1 px top inset rim line, obsidian preset only, clipped to the base radius.
    // The line sits inside a transparent rounded wrapper that carries the base
    // corner radius and clips to it; a bare 1 px rect clamps its own corner radius
    // to its height, so it could not conform to the base silhouette.
    Rectangle {
        id: rimLayer
        anchors.fill: parent
        radius: root.radius
        clip: true
        color: "transparent"
        visible: Theme.glassEnabled && Theme.glassPreset === "obsidian"
        z: 3.5

        Rectangle {
            id: rimLine
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Math.min(1, root.borderWidth)
            height: 1
            color: Theme.glassEnabled && Theme.glassPreset === "obsidian" ? Theme.glassObsidianRimStrong : "transparent"
            opacity: 0.5
        }
    }

    // 4. Clipped diagonal sheen sweep.
    Item {
        id: sheenLayer
        anchors.fill: parent
        anchors.margins: Math.min(1, root.borderWidth)
        clip: true
        visible: root.sheen && Theme.glassEnabled && Theme.sheenEnabled
        z: 4

        Rectangle {
            id: sheenBand
            width: parent.width * 0.14
            height: parent.height * 1.4
            y: -parent.height * 0.2
            rotation: 16
            radius: width / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: Theme.glassHighlightSoft }
                GradientStop { position: 1.0; color: "transparent" }
            }
            opacity: Theme.glassPreset === "obsidian" ? root.sheenOpacity * 0.7 : root.sheenOpacity

            SequentialAnimation on x {
                running: root.sheenActive && sheenLayer.visible
                loops: Animation.Infinite
                NumberAnimation {
                    from: -sheenBand.width * 1.5
                    to: sheenLayer.width + sheenBand.width
                    duration: root.sheenDuration
                    easing.type: Easing.InOutSine
                }
                PauseAnimation { duration: root.sheenPause }
            }
        }
    }

    // 5. Consumer content, always above the decorative layers.
    Item {
        id: contentLayer
        anchors.fill: parent
        z: 5
    }
}
