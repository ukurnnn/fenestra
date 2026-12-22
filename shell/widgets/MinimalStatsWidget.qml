import QtQuick
import ".."
import "." as Parts

// Real text at the requested scale, so the passive input region remains in
// actual layer coordinates. No card, duplicated shadows or blurred texture.
Item {
    id: root
    property bool alignRight: false
    property real uiScale: 1
    property real cellWidth: 145 * FontConfig.scale
    property real cellHeight: 88 * FontConfig.scale
    property real gap: 24
    property string cpuLabel: I18n.t("Процессор", "Processor")
    property string ramLabel: I18n.t("Память", "Memory")
    property string cpuDetail: ""
    property string ramDetail: ""
    property real cpuValue: SystemStats.cpuHistory.length > 1 ? SystemStats.cpuUsage : -1
    property real ramValue: SystemStats.ramTotalMb > 0 ? SystemStats.ramUsage : -1
    readonly property bool vertical: WidgetConfig.statsOrientation === "column"
    readonly property alias maskArea: inkBounds

    // Outside edit mode, leave trailing whitespace out of the input region.
    Item {
        id: inkBounds
        readonly property real firstLeft: cpu.x + (root.alignRight ? cpu.width - cpu.implicitWidth : 0)
        readonly property real secondLeft: memory.x + (root.alignRight ? memory.width - memory.implicitWidth : 0)
        x: metrics.x + Math.min(firstLeft, secondLeft)
        y: metrics.y + Math.min(cpu.y, memory.y)
        width: Math.max(firstLeft + cpu.implicitWidth, secondLeft + memory.implicitWidth) - Math.min(firstLeft, secondLeft)
        height: Math.max(cpu.y + cpu.implicitHeight, memory.y + memory.implicitHeight) - Math.min(cpu.y, memory.y)
    }

    Item {
        id: metrics
        width: (root.vertical ? root.cellWidth : 2 * root.cellWidth + root.gap) * root.uiScale
        height: (root.vertical ? 2 * root.cellHeight + root.gap : root.cellHeight) * root.uiScale
        x: root.alignRight ? parent.width - width : 0
        anchors.verticalCenter: parent.verticalCenter
        Parts.DesktopMetricReadout {
            id: cpu
            width: root.cellWidth * root.uiScale
            y: (root.cellHeight * root.uiScale - implicitHeight) / 2
            uiScale: root.uiScale
            label: root.cpuLabel; detail: root.cpuDetail; value: root.cpuValue
            onWallpaper: true; alignRight: root.alignRight
        }
        Parts.DesktopMetricReadout {
            id: memory
            width: cpu.width
            x: root.vertical ? 0 : (root.cellWidth + root.gap) * root.uiScale
            y: cpu.y + (root.vertical ? (root.cellHeight + root.gap) * root.uiScale : 0)
            uiScale: root.uiScale
            label: root.ramLabel; detail: root.ramDetail; value: root.ramValue
            onWallpaper: true; alignRight: root.alignRight
        }
    }
}
