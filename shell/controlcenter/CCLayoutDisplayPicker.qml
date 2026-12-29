pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

// Changes the inspected output only. Opening a page never writes a profile,
// moves the settings window or changes the global keyboard/notification target.
CCChoiceGrid {
    id: picker
    required property var controller
    required property var navigation
    readonly property bool local: Quickshell.screens.length > 1 || MonitorLayouts.custom
    readonly property var output: controller?.layoutScreen ?? controller?.screen ?? MonitorLayouts.primary

    visible: local
    width: parent.width
    minTileWidth: Math.round(158 * FontConfig.scale)
    maxTileWidth: Math.round(230 * FontConfig.scale)
    maxColumns: 4
    tileHeight: Math.round(55 * FontConfig.scale)
    model: local ? Quickshell.screens : []
    tileDelegate: CCAction {
        kind: CCAction.Choice
        required property var modelData
        required property int index
        Layout.preferredWidth: picker.tileWidth
        Layout.preferredHeight: picker.tileHeight
        active: picker.output === modelData
        keyboardFocused: picker.navigation.isFocused(picker, index)
        text: modelData?.name ?? ""
        subtext: modelData ? modelData.width + " × " + modelData.height + " · "
            + Math.round(100 * MonitorLayouts.scaleFor(modelData)) + "%" : ""
        onClicked: if (picker.controller) picker.controller.layoutOutputId = MonitorLayouts.idFor(modelData)
    }
}
