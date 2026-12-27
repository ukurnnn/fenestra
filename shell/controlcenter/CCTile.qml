pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: tile

    property color ink: Theme.tileInk(active, hovered, false, color)
    property color detailInk: Theme.tileInk(active, hovered, true, color)
    property string text: ""
    property string subtext: ""
    // Opt in for compact actions; genuine choice/sample tiles remain stacked.
    property bool inlineContent: false
    // Opt in for descriptive cards; all existing compact tile subtitles stay single-line.
    property int subtextMaximumLineCount: 1
    property string icon: ""
    // Optional native artwork instead of a glyph; empty tiles do not instantiate it.
    property Component iconDelegate: null
    property int iconPixelSize: 18
    property bool active: false
    property bool keyboardFocused: false
    property bool hovered: tileMouse.containsMouse

    readonly property bool motion: visible && enabled && Theme.motionEnabled && (!Window.window || Window.window.visible)
    readonly property int pressTime: Theme.materialMotion ? Theme.materialFade : Math.round(Theme.motionFeedback / 2)
    readonly property bool down: enabled && (tileMouse.containsPress || keyPress.running)
    readonly property bool engaged: enabled && (hovered || keyboardFocused)

    signal clicked()

    // The focus model calls activate(); pointer clicks already have a physical
    // press. The action is synchronous in both cases, even with motion disabled.
    function activate() {
        if (!enabled) return
        if (motion) keyPress.restart()
        clicked()
    }
    Timer { id: keyPress; interval: tile.pressTime }
    onMotionChanged: if (!motion) keyPress.stop()

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: subtext
    Accessible.onPressAction: tile.activate()
    opacity: enabled ? 1 : Theme.disabledOpacity

    // Move the ink, not the hit target: a press on the last pixel is still a
    // click on release. The focus ring likewise stays full-size and immediate.
    readonly property real pressure: pressMotion.value
    readonly property real shapeRadius: shapeMotion.value
    readonly property real restingRadius: Theme.materialActive && active ? height / 2 : Theme.tileRadius
    readonly property real pressedBlend: Math.max(0, Math.min(1, pressure))
    readonly property real contentScale: !motion ? 1
        : 1 - (Theme.materialActive ? (1 - Theme.tilePressScale) : Theme.glassEnabled ? 0.016 * Theme.motionIntensity : 0) * pressure
            + (Theme.tileHoverScale - 1) * hoverMotion.value * (1 - pressedBlend)
    CCMotionValue {
        id: pressMotion
        targetValue: tile.down ? 1 : 0
        animate: tile.motion
        duration: tile.down ? tile.pressTime : Theme.materialMotion ? Theme.materialFast : Theme.motionFeedback
        easingType: !tile.down && Theme.materialMotion ? Easing.OutBack : Easing.OutCubic
        overshoot: Theme.motionOvershoot
    }
    CCMotionValue {
        id: hoverMotion
        targetValue: tile.hovered && tile.enabled ? 1 : 0
        animate: tile.motion
        duration: Theme.motionFeedback
    }
    CCMotionValue {
        id: shapeMotion
        targetValue: tile.restingRadius
        animate: tile.motion && Theme.materialActive
        duration: Theme.materialFast
        range: Math.max(1, tile.height / 2)
    }
    radius: Theme.materialMotion && motion
        ? shapeRadius + (Math.min(10, height / 4) - shapeRadius) * pressedBlend : restingRadius
    property color targetFill: Theme.tileFill(active, hovered)
    color: fillMotion.value
    CCMotionColor {
        id: fillMotion
        targetValue: tile.targetFill
        animate: tile.motion && !Theme.glassEnabled
        duration: Theme.motionFeedback
    }
    border.color: tile.keyboardFocused ? Theme.controlFocusInk(tile.color, tile.ink) : (tile.active ? Theme.accent : Theme.chipFillHover)
    border.width: tile.keyboardFocused ? Theme.focusWidth : (Theme.materialActive ? 0 : 1)


    Rectangle {
        anchors.fill: parent
        radius: tile.radius
        visible: !Theme.glassEnabled
        color: tile.ink
        opacity: tile.motion ? (Theme.materialMotion ? 0.05 : 0.12) * tile.pressedBlend
            + (Theme.materialActive && tile.active ? 0.08 * hoverMotion.value * (1 - tile.pressedBlend) : 0)
            : tile.down ? 0.08 : 0
    }

    // A small reflection on the rim, not a second translucent fill over text.
    Rectangle {
        visible: Theme.glassEnabled && tile.engaged
        anchors.horizontalCenter: parent.horizontalCenter
        y: 1
        width: Math.min(42, parent.width * 0.32)
        height: 1
        color: tile.ink
        opacity: tile.motion ? 0.36 - 0.17 * tile.pressedBlend : 0.36
    }

    MaterialPress {
        surface: tile
        input: tileMouse
        keyboardPress: keyPress.running
        ink: tile.ink
    }

    Column {
        visible: !tile.inlineContent
        anchors.centerIn: parent
        width: parent.width - 16
        spacing: 4
        scale: tile.contentScale
        transform: Translate { y: Theme.glassEnabled && tile.motion ? 1.5 * Theme.motionIntensity * tile.pressedBlend : 0 }

        Loader {
            anchors.horizontalCenter: parent.horizontalCenter
            active: !tile.inlineContent && tile.iconDelegate !== null
            visible: active
            sourceComponent: tile.iconDelegate
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: tile.icon
            visible: tile.iconDelegate === null && tile.icon !== ""
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round((tile.iconPixelSize) * FontConfig.scale)}

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: tile.text
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            color: tile.ink
            font.family: FontConfig.family
            font.pixelSize: Math.round((11) * FontConfig.scale)}

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: tile.subtext
            textFormat: Text.PlainText
            visible: tile.subtext !== ""
            wrapMode: Text.Wrap
            maximumLineCount: tile.subtextMaximumLineCount
            elide: Text.ElideRight
            color: tile.detailInk
            font.family: FontConfig.family
            font.pixelSize: Math.round((10) * FontConfig.scale)}
    }

    // Instantiate the inline presentation only when requested. The same full-size
    // tile keeps its existing hit target, keyboard focus, and press feedback.
    Loader {
        anchors.centerIn: parent
        width: Math.max(0, tile.width - 16)
        height: item ? item.implicitHeight : 0
        active: tile.inlineContent
        visible: active
        scale: tile.contentScale
        transform: Translate { y: Theme.glassEnabled && tile.motion ? 1.5 * Theme.motionIntensity * tile.pressedBlend : 0 }
        sourceComponent: RowLayout {
            id: inlineRow
            spacing: Math.max(6, Math.round(8 * FontConfig.scale))
            // Compact cards have an explicit height. Give the title room to wrap
            // when only it is present, and reserve one subtitle line otherwise.
            readonly property real lineBudget: Math.max(0, tile.height - 8)
            readonly property real titleLine: Math.max(1, titleMetrics.height, titleMetrics.lineSpacing)
            readonly property real detailLine: Math.max(1, detailMetrics.height, detailMetrics.lineSpacing)

            FontMetrics { id: titleMetrics; font: titleLabel.font }
            FontMetrics { id: detailMetrics; font: detailLabel.font }

            Item {
                visible: tile.iconDelegate !== null || tile.icon !== ""
                Layout.preferredWidth: artwork.active ? artwork.width : glyph.implicitWidth
                Layout.preferredHeight: artwork.active ? artwork.height : glyph.implicitHeight
                Layout.alignment: Qt.AlignVCenter
                Accessible.ignored: true

                // Do not resize a caller-provided icon to the surrounding row.
                Loader {
                    id: artwork
                    anchors.centerIn: parent
                    active: tile.iconDelegate !== null
                    visible: active
                    sourceComponent: tile.iconDelegate
                }
                Text {
                    id: glyph
                    anchors.centerIn: parent
                    visible: !artwork.active
                    text: tile.icon
                    color: tile.ink
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(tile.iconPixelSize * FontConfig.scale)
                }
            }

            Column {
                id: labels
                visible: tile.text !== "" || tile.subtext !== ""
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    id: titleLabel
                    visible: tile.text !== ""
                    width: parent.width
                    text: tile.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: Math.max(1, Math.min(2, Math.floor((inlineRow.lineBudget
                        - (detailLabel.visible ? inlineRow.detailLine + labels.spacing : 0)) / inlineRow.titleLine)))
                    elide: Text.ElideRight
                    color: tile.ink
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                }

                Text {
                    id: detailLabel
                    visible: tile.subtext !== ""
                    width: parent.width
                    text: tile.subtext
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: Math.max(1, Math.min(tile.subtextMaximumLineCount,
                        Math.floor((inlineRow.lineBudget - (titleLabel.visible ? titleLabel.height + labels.spacing : 0))
                            / inlineRow.detailLine)))
                    elide: Text.ElideRight
                    color: tile.detailInk
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(10 * FontConfig.scale)
                }
            }
        }
    }

    MouseArea {
        id: tileMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
