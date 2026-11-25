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

    // 3. Soft top highlight fading into the panel. Keep the rectangle at full
    // surface height so its radius is not clamped by a short band; the gradient
    // makes only the top 20% visible and keeps the glow inside the base corners.
    Rectangle {
        anchors.fill: parent
        anchors.margins: Math.min(1, root.borderWidth)
        radius: Math.max(0, root.radius - 1)
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.innerGlow }
            GradientStop { position: 0.20; color: "transparent" }
            GradientStop { position: 1.0; color: "transparent" }
        }
        opacity: Theme.glassPreset === "obsidian" ? 0.7 : 1.0
        visible: root.highlight && Theme.glassEnabled
        z: 3
    }

    // 1 px top inset rim line, obsidian preset only. A full-height rounded
    // rectangle with a one-pixel gradient stop follows the base silhouette;
    // clip would only cut a rectangular hole and the corners would leak.
    Rectangle {
        id: rimLayer
        anchors.fill: parent
        anchors.margins: Math.min(1, root.borderWidth)
        radius: Math.max(0, root.radius - 1)
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: Theme.glassEnabled && Theme.glassPreset === "obsidian" ? Theme.glassObsidianRimStrong : "transparent"
            }
            GradientStop { position: 1 / Math.max(1, rimLayer.height); color: "transparent" }
            GradientStop { position: 1.0; color: "transparent" }
        }
        opacity: 0.5
        visible: Theme.glassEnabled && Theme.glassPreset === "obsidian"
        z: 3.5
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
