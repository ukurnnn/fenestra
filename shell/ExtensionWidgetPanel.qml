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
    visible: !ExtensionService.disabled && (ExtensionService.desktopLeft.length + ExtensionService.desktopRight.length > 0)
    anchors { left: true; right: true; top: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "fenestra-extension-widgets"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property bool hasDock: DockConfig.enabled && DockConfig.resolvedPins.length > 0
    readonly property string barEdge: typeof BarConfig.edgeOn === "function" ? BarConfig.edgeOn(screen) : BarConfig.position
    readonly property string dockEdge: typeof DockConfig.edgeOn === "function" ? DockConfig.edgeOn(screen)
                                                                    : hasDock ? DockConfig.position : ""
    readonly property var reserves: Geometry.insets(width, height, barEdge, BarConfig.panelThickness, dockEdge,
        dockEdge ? Math.round((DockConfig.effectiveIconSize ?? DockConfig.iconSize) * 1.9) + 8 : 0)
    readonly property real usableW: Math.max(0, width - reserves.left - reserves.right)
    readonly property real usableH: Math.max(0, height - reserves.top - reserves.bottom)
    readonly property int sides: ExtensionService.desktopLeft.length && ExtensionService.desktopRight.length ? 2 : 1
    readonly property int shelfWidth: Math.max(0, Math.min(Math.ceil(216 * FontConfig.scale),
        Math.floor((usableW - (sides === 2 ? 8 : 0)) / sides)))
    readonly property int limit: shelfWidth < 96 ? 0 : Math.min(3, Math.floor((usableH + 6) / (Math.ceil(70 * FontConfig.scale) + 6)))

    component Side: ExtensionWidgetShelf {
        required property bool leftSide
        width: panel.shelfWidth
        widgets: (leftSide ? ExtensionService.desktopLeft : ExtensionService.desktopRight).slice(0, panel.limit)
        x: leftSide ? panel.reserves.left : panel.width - panel.reserves.right - width
        y: panel.reserves.top + Math.floor((panel.usableH - implicitHeight) / 2)
    }
    Side { leftSide: true; objectName: "extension-desktop-left" }
    Side { leftSide: false; objectName: "extension-desktop-right" }
}
