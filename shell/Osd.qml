import QtQuick
import "audio" as AudioWidgets
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: root
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Math.max(120, Math.ceil(pill.height) + 60)
    color: "transparent"
    // Keep the layer mapped until the final faded frame. A new event can
    // reverse an in-flight exit without remapping a transparent surface.
    visible: (showing || reveal.progress > 0) && !!presentedOn && Quickshell.screens.includes(presentedOn)
    exclusiveZone: 0
    mask: Region {} // Feedback only; never intercept a click through the pill.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    NativePanelBackdrop {
        id: nativeBackdrop
        host: root
        target: pill
        cornerRadius: pill.radius
        presenting: reveal.progress > 0
    }
    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !nativeBackdrop.layerRequested && reveal.progress > 0 ? pill : null; radius: pill.radius }
    }

    property bool showing: false
    property string icon: ""
    property string label: ""
    property string kind: ""
    readonly property bool levelFeedback: kind === "volume" || kind === "brightness" || kind === "microphone"
    // Quickshell's item-backed Region invalidates on x/y/width/height,
    // not on custom Translate or scale changes. Keep both legacy blur and
    // the native backdrop on the actual animated card bounds.
    readonly property bool geometryReveal: (Theme.glassEnabled && Theme.glassBlur) || nativeBackdrop.requested
    readonly property real revealTravel: (1 - (geometryReveal
        ? Math.max(0, Math.min(1, reveal.spatialProgress)) : reveal.spatialProgress)) * 30 * Theme.motionIntensity
    readonly property bool hasLevel: Number.isFinite(value) && value >= 0 && maxValue > 0
    readonly property real fraction: hasLevel ? Math.max(0, Math.min(1, value / maxValue)) : 0
    readonly property string title: {
        if (kind === "volume") return muted ? I18n.t("Звук выключен", "Sound muted") : I18n.t("Громкость", "Volume")
        if (kind === "microphone") return muted ? I18n.t("Микрофон выключен", "Mic muted") : I18n.t("Микрофон", "Microphone")
        if (kind === "brightness") return I18n.t("Яркость", "Brightness")
        return label
    }
    readonly property color tint: muted ? Theme.red : kind === "brightness" ? Theme.yellow
                                      : kind === "microphone" ? Theme.accent2 : Theme.accent
    property real value: -1
    property real maxValue: 100
    property bool muted: false

    property var presentedOn: null
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (root.showing && !Quickshell.screens.includes(root.presentedOn)) {
                root.showing = false
                hideTimer.stop()
            }
        }
    }

    function showOsd(opts, output) {
        if (!opts) return
        const source = output && Quickshell.screens.includes(output) ? output : MonitorLayouts.target
        if (!source) return
        presentedOn = source
        if (screen !== source) screen = source
        root.kind = opts.kind || ""
        root.icon = opts.icon || ""
        root.label = opts.label || ""
        root.value = (opts.value !== undefined) ? Number(opts.value) : -1
        root.maxValue = (opts.maxValue !== undefined) ? Number(opts.maxValue) : 100
        root.muted = opts.muted === true
        root.showing = true
        hideTimer.restart()
    }

    PopupReveal { id: reveal; shown: root.showing; animateExit: true }

    Timer {
        id: hideTimer
        interval: root.kind === "error" ? 3200 : root.kind === "progress" ? 2400 : 1600
        repeat: false
        onTriggered: root.showing = false
    }

    GlassSurface {
        id: pill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        // Preserve the usual slide, but on blur-backed cards move real
        // geometry and clamp the spring inside the mapped layer surface.
        anchors.bottomMargin: 60 - (root.geometryReveal ? root.revealTravel : 0)
        transform: Translate { y: root.geometryReveal ? 0 : root.revealTravel }
        width: Math.min(Math.max(1, root.width - 16), 300 * Theme.popupWidthScale)
        height: Math.ceil(Math.max(iconTile.implicitHeight, feedbackContent.implicitHeight)) + 24
        radius: Math.min(height / 2, Theme.popupRadius)
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        readingSurface: true
        materialKind: "panel"
        compositorGlass: nativeBackdrop.engaged
        animateColor: true
        opacity: nativeBackdrop.engaged ? 1 : reveal.progress
        contentOpacity: nativeBackdrop.engaged ? reveal.progress : 1
        scale: root.geometryReveal ? 1 : 1 - (1 - reveal.spatialProgress) * 0.04 * Theme.motionIntensity
        transformOrigin: Item.Bottom
        Accessible.role: Accessible.StaticText
        Accessible.name: root.label || root.title

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14; anchors.rightMargin: 16
            anchors.topMargin: 12; anchors.bottomMargin: 12
            spacing: 12

            Rectangle {
                id: iconTile
                implicitWidth: Math.round(36 * Theme.popupWidthScale)
                implicitHeight: implicitWidth
                radius: height / 2
                color: Qt.tint(Theme.bg, Qt.rgba(root.tint.r, root.tint.g, root.tint.b, .17))
                AudioWidgets.SoundGlyph {
                    anchors.centerIn: parent
                    visible: root.levelFeedback || root.kind === "layout"
                    kind: root.kind; muted: root.muted
                    width: Math.round(21 * Theme.popupWidthScale); height: width
                    ink: Theme.readableInk(root.tint, iconTile.color)
                }
                Text {
                    anchors.centerIn: parent
                    visible: !root.levelFeedback && root.kind !== "layout"
                    text: root.icon; font.family: FontConfig.family
                    font.pixelSize: Math.round(18 * FontConfig.scale)
                    color: Theme.readableInk(root.tint, iconTile.color)
                }
            }

            ColumnLayout {
                id: feedbackContent
                Layout.fillWidth: true; Layout.minimumWidth: 0
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true; spacing: 6
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: root.title; textFormat: Text.PlainText
                        font.family: FontConfig.family; font.pixelSize: Math.round(14 * FontConfig.scale)
                        font.weight: Font.DemiBold; color: Theme.glassPanelInk
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        maximumLineCount: 2; elide: Text.ElideRight
                    }
                    Text {
                        visible: root.levelFeedback && root.hasLevel
                        text: Math.round(root.value) + (root.maxValue === 100 ? "%" : "")
                        color: Theme.readableInk(root.tint, Theme.bg)
                        font.family: FontConfig.family; font.pixelSize: Math.round(16 * FontConfig.scale)
                        font.weight: Font.DemiBold
                    }
                }
                Rectangle {
                    visible: root.hasLevel
                    Layout.fillWidth: true; implicitHeight: 5; radius: height / 2
                    color: Qt.tint(Theme.bg, Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, .2))
                    Rectangle {
                        width: parent.width * root.fraction
                        height: parent.height; radius: height / 2
                        color: Theme.readableInk(root.tint, Theme.bg)
                        Behavior on width { NumberAnimation { duration: Theme.motionFeedback; easing.type: Easing.OutQuad } }
                    }
                }
            }
        }
    }
}
