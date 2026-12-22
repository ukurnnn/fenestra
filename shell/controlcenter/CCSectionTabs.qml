pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tabsBar
    required property var tabs
    required property string current
    signal selected(string id)

    implicitWidth: Math.round(242 * FontConfig.scale)
    implicitHeight: Math.max(34, 28 * FontConfig.scale)
    radius: height / 2
    color: Theme.tileFill(false, false)
    border.color: Theme.glassEnabled ? Theme.glassBorder : Theme.surface1
    readonly property real cell: Math.max(0, width - 6) / Math.max(1, tabs.length)
    readonly property int activeIndex: Math.max(0, tabs.findIndex(p => p.id === current))

    // The leading edge moves ahead of the trailing edge. Only the painted
    // capsule stretches, so label positions and hit areas stay fixed.
    Rectangle {
        id: pill
        property real progress: tabsBar.activeIndex
        Behavior on progress {
            enabled: tabsBar.visible && Theme.motionEnabled
            SpringAnimation { spring: 4.5; damping: 0.38; epsilon: 0.001 }
        }
        readonly property real phase: Math.max(0, Math.min(tabsBar.tabs.length - 1, progress))
        readonly property real stretch: 0.20 * Math.abs(Math.sin(Math.PI * phase))
        x: 3 + (phase - stretch) * tabsBar.cell
        y: 3 + stretch * 5
        width: (1 + 2 * stretch) * tabsBar.cell
        height: parent.height - 2 * y
        radius: height / 2
        color: Theme.tileFill(true, false)
        border.color: Theme.accent
    }

    Repeater {
        model: tabsBar.tabs
        delegate: Item {
            id: tab
            required property int index
            required property var modelData
            // The animated capsule has a visual inset, not an input inset.
            // Make adjacent segments cover the full painted control, including
            // the ends, with stable boundaries while the pill is moving.
            width: tabsBar.width / Math.max(1, tabsBar.tabs.length)
            height: tabsBar.height
            x: index * width
            Accessible.role: Accessible.PageTab
            Accessible.name: modelData.label
            Accessible.selected: index === tabsBar.activeIndex
            Accessible.onPressAction: tabsBar.selected(modelData.id)
            Text {
                anchors.centerIn: parent
                width: parent.width - 8
                horizontalAlignment: Text.AlignHCenter
                text: tab.modelData.label
                elide: Text.ElideRight
                font.family: FontConfig.family
                font.pixelSize: Math.round(12 * FontConfig.scale)
                font.bold: tab.index === tabsBar.activeIndex
                color: tab.index === Math.round(pill.phase)
                    ? Theme.tileInk(true, false, false, pill.color)
                    : Theme.tileInk(false, false, !mouse.containsMouse, tabsBar.color)
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tabsBar.selected(tab.modelData.id)
            }
        }
    }
}
