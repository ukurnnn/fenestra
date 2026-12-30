import QtQuick
import ".."
import "." as Parts

// Render text at the requested scale without a card or blur layer.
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
    property bool vertical: WidgetConfig.statsOrientation === "column"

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
