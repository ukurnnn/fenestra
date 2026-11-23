import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: launcher

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    visible: false
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.keyboardFocus: launcher.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string commandText: ""

    IpcHandler {
        target: "launcher"
        function toggle(): void { launcher.visible = !launcher.visible }
    }

    function currentCommand() {
        var t = (searchField.text || "")
        if (t.startsWith(">")) t = t.substring(1)
        return t.trim()
    }

    function runCommand() {
        var cmd = currentCommand()
        if (cmd === "") return
        Quickshell.execDetached(["bash", "-lc", cmd])
        launcher.visible = false
    }

    MouseArea {
        anchors.fill: parent
        onClicked: launcher.visible = false
    }

    Rectangle {
        id: box
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: launcher.visible ? 18 : -height - 20
        width: Math.min(760, parent.width - 40)
        height: launcher.visible ? 170 : 0
        radius: 18
        color: Theme.glassPanel
        border.color: Theme.glassBorderStrong
        border.width: 1
        clip: true
        opacity: launcher.visible ? 1 : 0

        Behavior on anchors.bottomMargin { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on color { ColorAnimation { duration: 180 } }
        Behavior on border.color { ColorAnimation { duration: 180 } }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(0, parent.radius - 1)
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.glassHighlight }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        MouseArea { anchors.fill: parent; onClicked: {} }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 48
                radius: 12
                color: Theme.surface
                border.color: searchField.activeFocus ? Theme.accent : Theme.surface1
                border.width: 1
                Behavior on border.color { ColorAnimation { duration: 150 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: "󰆍"
                        color: Theme.accent
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 18
                    }

                    TextField {
                        id: searchField
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        background: null
                        color: Theme.fg
                        placeholderTextColor: Theme.fgMuted
                        placeholderText: "> команда"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                        selectByMouse: true
                        onTextChanged: launcher.commandText = text
                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_Escape) {
                                launcher.visible = false
                                event.accepted = true
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                launcher.runCommand()
                                event.accepted = true
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: Theme.surface
                border.color: launcher.currentCommand() !== "" ? Theme.accent : Theme.surface1
                border.width: 1
                opacity: 0.95

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Text {
                        text: "󰆍"
                        color: launcher.currentCommand() !== "" ? Theme.accent : Theme.fgMuted
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: launcher.currentCommand() !== "" ? launcher.currentCommand() : "Введите команду после >"
                            color: launcher.currentCommand() !== "" ? Theme.fg : Theme.fgMuted
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: launcher.currentCommand() !== "" ? "Enter — запустить в shell" : "Пример: > firefox"
                            color: Theme.fgMuted
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        visible: launcher.currentCommand() !== ""
                        radius: 6
                        color: Theme.accent
                        implicitWidth: runLabel.implicitWidth + 12
                        implicitHeight: 22
                        Text {
                            id: runLabel
                            anchors.centerIn: parent
                            text: "RUN"
                            color: Theme.bg
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: launcher.currentCommand() !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: launcher.runCommand()
                }
            }
        }
    }

    onVisibleChanged: {
        if (visible) {
            searchField.text = "> "
            launcher.commandText = searchField.text
            searchField.forceActiveFocus()
            searchField.cursorPosition = searchField.text.length
        }
    }
}
