pragma ComponentBehavior: Bound
import QtQuick
import ".."

Rectangle {
    id: tabsBar
    required property var tabs
    required property string current
    signal selected(string id)
    property bool keyboardFocused: false

    implicitWidth: Math.round(242 * FontConfig.scale)
    implicitHeight: Math.max(34, 28 * FontConfig.scale)
    radius: CCDesign.compact ? 5 : height / 2
    color: Theme.tileFill(false, false)
    border.width: keyboardFocused ? Theme.focusWidth : 1
    border.color: keyboardFocused ? Theme.controlFocusInk(color, Theme.tileInk(false, false, false, color)) : CCDesign.rule
    readonly property real cell: Math.max(0, width - 6) / Math.max(1, tabs.length)
    readonly property int activeIndex: Math.max(0, tabs.findIndex(p => p.id === current))
    readonly property bool motion: visible && enabled && Theme.motionEnabled && (!Window.window || Window.window.visible)

    // One finite normalized motion drives painted geometry. Reversal retargets
    // mid-flight; disabling motion snaps and leaves the hit regions untouched.
    CCMotionValue {
        id: selectionMotion
        targetValue: tabsBar.activeIndex
        animate: tabsBar.motion
        duration: Theme.motionLayout
        range: 1
        easingType: Easing.OutCubic
    }

    Repeater {
        model: tabsBar.tabs
        delegate: Item {
            id: tab
            required property int index
            required property var modelData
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
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: FontConfig.family
                font.pixelSize: Math.round(12 * FontConfig.scale)
                font.bold: tab.index === tabsBar.activeIndex
                color: Theme.tileInk(false, false, !mouse.containsMouse, tabsBar.color)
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

    // The capsule covers the ordinary labels and paints a selected-ink copy
    // clipped to its *current* bounds. This avoids flashing dark text outside
    // a light moving capsule (or the reverse) when switching back rapidly.
    Rectangle {
        id: pill
        objectName: "cc-section-pill"
        z: 1
        readonly property real progress: selectionMotion.value
        readonly property real phase: Math.max(0, Math.min(tabsBar.tabs.length - 1, progress))
        readonly property real stretch: tabsBar.motion ? 0.20 * Theme.motionIntensity * Math.abs(Math.sin(Math.PI * phase)) : 0
        readonly property real leftEdge: Math.max(0, phase - stretch)
        readonly property real rightEdge: Math.min(tabsBar.tabs.length, phase + 1 + stretch)
        x: 3 + leftEdge * tabsBar.cell
        y: 3 + stretch * 5
        width: Math.max(0, rightEdge - leftEdge) * tabsBar.cell
        height: parent.height - 2 * y
        radius: CCDesign.compact ? 5 : height / 2
        color: Theme.tileFill(true, false)
        border.color: Theme.accent
        clip: true

        Repeater {
            model: tabsBar.tabs
            delegate: Text {
                required property int index
                required property var modelData
                readonly property real segment: tabsBar.width / Math.max(1, tabsBar.tabs.length)
                x: index * segment + 4 - pill.x
                width: Math.max(0, segment - 8)
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignHCenter
                text: modelData.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: FontConfig.family
                font.pixelSize: Math.round(12 * FontConfig.scale)
                font.bold: index === tabsBar.activeIndex
                color: Theme.tileInk(true, false, false, pill.color)
                Accessible.ignored: true
            }
        }
    }
}
