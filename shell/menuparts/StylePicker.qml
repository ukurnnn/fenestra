pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import ".."

GlassSurface {
    id: picker
    signal dismissed()
    implicitWidth: 450
    implicitHeight: menuContent.implicitHeight + 40
    radius: Theme.popupRadius
    base: Theme.glassPanelStrong
    edge: Theme.glassBorderStrong
    readingSurface: true
    highlight: true
    animateColor: true
    focus: true

    readonly property var choices: [
        { key: "glass", title: I18n.t("Стекло", "Glass"), icon: "󰖔" },
        { key: "material", title: "Material UI", icon: "󰏘" },
        { key: "classic", title: I18n.t("Классика", "Classic"), icon: "󰕰" }
    ]
    property int focusIndex: 0
    function choose(index) {
        const choice = choices[index]
        if (!choice) return
        Theme.setUiStyle(choice.key)
        picker.dismissed()
    }
    function step(delta) { focusIndex = (focusIndex + delta + choices.length) % choices.length }
    function revealChoice() {
        const tile = choicesRep.itemAt(focusIndex)
        if (!tile) return
        const y = tile.mapToItem(menuContent, 0, 0).y
        scroll.contentY = Math.max(0, Math.min(scroll.contentHeight - scroll.height,
            Math.min(y, Math.max(scroll.contentY, y + tile.height - scroll.height))))
    }
    onFocusIndexChanged: Qt.callLater(revealChoice)
    function openPicker() {
        focusIndex = Math.max(0, choices.findIndex(choice => choice.key === Theme.uiStyle))
        forceActiveFocus()
        Qt.callLater(revealChoice)
    }

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Backtab: case Qt.Key_Left: case Qt.Key_Up: case Qt.Key_H: picker.step(-1); break
        case Qt.Key_Tab: case Qt.Key_Right: case Qt.Key_Down: case Qt.Key_L: picker.step(1); break
        case Qt.Key_Home: picker.focusIndex = 0; break
        case Qt.Key_End: picker.focusIndex = picker.choices.length - 1; break
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: picker.choose(picker.focusIndex); break
        case Qt.Key_Escape: picker.dismissed(); break
        default: return
        }
        event.accepted = true
    }
    MouseArea { anchors.fill: parent }
    Flickable {
        id: scroll
        anchors.fill: parent
        anchors.margins: 20
        clip: true
        contentWidth: width
        contentHeight: menuContent.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }
        ColumnLayout {
            id: menuContent
            width: scroll.width
            spacing: 14
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Стиль интерфейса", "Interface style")
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(16 * FontConfig.scale)
                    font.bold: true
                    wrapMode: Text.Wrap
                }
                Rectangle {
                    implicitWidth: 32; implicitHeight: 32; radius: 8
                    color: closeArea.containsMouse ? Theme.chipFillHover : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: I18n.t("Закрыть", "Close")
                    Accessible.onPressAction: picker.dismissed()
                    Text { anchors.centerIn: parent; text: "×"; color: Theme.fg; font.pixelSize: 22 }
                    MouseArea { id: closeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: picker.dismissed() }
                }
            }
            GridLayout {
                Layout.fillWidth: true
                columns: picker.width >= 330 * Theme.popupWidthScale ? 3 : 1
                rowSpacing: 6; columnSpacing: 8
                Repeater {
                    id: choicesRep
                    model: picker.choices
                    CCTile {
                        required property int index
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: Math.round((picker.width >= 330 * Theme.popupWidthScale ? 78 : 56) * FontConfig.scale)
                        text: modelData.title
                        icon: modelData.icon
                        active: Theme.uiStyle === modelData.key
                        keyboardFocused: picker.focusIndex === index
                        onClicked: picker.choose(index)
                    }
                }
            }
        }
    }
}
