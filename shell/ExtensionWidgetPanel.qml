pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "."
import "widgets/WidgetGeometry.js" as Geometry

// An optional passive surface in the same display coordinate space as stock widgets.
PanelWindow {
    id: panel
    Component.onCompleted: ExtensionService.ensureLoaded()
    property var output: MonitorLayouts.primary
    screen: output
    readonly property var settings: MonitorLayouts.settings(output, "extensions")
    visible: !!output && settings.enabled && !ExtensionService.disabled
             && (ExtensionService.desktopLeft.length + ExtensionService.desktopRight.length > 0)
    anchors { left: true; right: true; top: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "fenestra-extension-widgets"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property var reserves: Geometry.screenInsets(width, height, MonitorLayouts, output)
    readonly property real usableW: Math.max(0, width - reserves.left - reserves.right)
    readonly property real usableH: Math.max(0, height - reserves.top - reserves.bottom)
    readonly property int sides: settings.position === "auto" && ExtensionService.desktopLeft.length
                                 && ExtensionService.desktopRight.length ? 2 : 1
    readonly property int shelfWidth: Math.max(0, Math.min(Math.ceil(216 * FontConfig.scale),
        Math.floor((usableW - (sides === 2 ? 8 : 0)) / sides)))
    readonly property int capacity: shelfWidth < 96 ? 0 : Math.floor((usableH + 6) / (Math.ceil(70 * FontConfig.scale) + 6))
    readonly property int limit: Math.min(3, capacity)

    // Auto keeps the extension's declared side. Moving the shelf explicitly
    // collects both groups on that edge without changing the manifest.
    function onSide(leftSide) {
        if (!visible || !limit) return []
        const left = ExtensionService.desktopLeft, right = ExtensionService.desktopRight
        if (settings.position === "auto") return (leftSide ? left : right).slice(0, limit)
        if (leftSide !== (settings.position === "left")) return []
        return left.concat(right).slice(0, Math.min(6, capacity))
    }
    readonly property rect widgetRect: leftStack.count ? leftStack.bounds : rightStack.bounds
    readonly property rect secondaryWidgetRect: leftStack.count ? rightStack.bounds : Qt.rect(0, 0, 0, 0)

    component Side: ExtensionWidgetShelf {
        required property bool leftSide
        width: panel.shelfWidth
        widgets: panel.onSide(leftSide)
        readonly property rect bounds: count ? Qt.rect(x, y, width, implicitHeight) : Qt.rect(0, 0, 0, 0)
        x: leftSide ? panel.reserves.left : panel.width - panel.reserves.right - width
        y: panel.reserves.top + Math.floor((panel.usableH - implicitHeight) / 2)
    }
    Side { id: leftStack; leftSide: true; objectName: "extension-desktop-left" }
    Side { id: rightStack; leftSide: false; objectName: "extension-desktop-right" }
}
