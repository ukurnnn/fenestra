pragma Singleton
import QtQuick
import ".."

// Local to Settings. Density and shapes are independent of popup geometry.
QtObject {
    readonly property bool compact: !Theme.glassEnabled && !Theme.materialActive
    readonly property int inset: compact ? 8 : 12
    readonly property int rowRadius: compact ? 5 : Theme.glassEnabled ? 10 : 14
    readonly property int groupRadius: compact ? 8 : Theme.glassEnabled ? 16 : 22
    readonly property int titleSize: Math.round((compact ? 19 : 23) * FontConfig.scale)
    readonly property int labelSize: Math.round((compact ? 12 : 13) * FontConfig.scale)
    readonly property int smallSize: Math.round(11 * FontConfig.scale)
    readonly property int menuHeight: Math.max(compact ? 34 : 40, Math.round(36 * FontConfig.scale))
    readonly property int feedback: Theme.motionEnabled ? Theme.motionFeedback : 0
    readonly property color rule: Theme.glassEnabled ? Theme.glassBorder
        : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, compact ? 0.21 : 0.12)
}
