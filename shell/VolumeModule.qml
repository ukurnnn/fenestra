import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Item {
    id: root
    readonly property var hostPanel: root.QsWindow.window
    implicitWidth: contentRow.implicitWidth
    implicitHeight: contentRow.implicitHeight

    property var popup: null
    readonly property bool popupHere: !!popup?.visible && popup.screen === root.hostPanel?.screen
    property var osd: null

    property var sink: Pipewire.defaultAudioSink
    property var sinkAudio: sink ? sink.audio : null

    property var source: Pipewire.defaultAudioSource
    property var sourceAudio: source ? source.audio : null

    function showSinkOsd() {
        if (!root.osd || !root.sinkAudio) return
        var muted = root.sinkAudio.muted
        var vol = Math.round(root.sinkAudio.volume * 100)
        var icon = muted ? "󰝟" : (vol < 30 ? "󰕿" : (vol < 70 ? "󰖀" : "󰕾"))
        root.osd.showOsd({ kind: "volume", icon: icon, label: muted ? (I18n.t("Звук: ", "Sound: ") + vol + I18n.t("% (выкл)", "% (muted)")) : (I18n.t("Громкость: ", "Volume: ") + vol + "%"), value: vol, muted: muted }, root.hostPanel?.screen)
    }

    function showSourceOsd(mutedOverride) {
        if (!root.osd || !root.sourceAudio) return
        var muted = (mutedOverride !== undefined) ? mutedOverride : root.sourceAudio.muted
        var vol = Math.round(root.sourceAudio.volume * 100)
        var icon = muted ? "󰍭" : "󰍬"
        root.osd.showOsd({ kind: "microphone", icon: icon, label: muted ? (I18n.t("Микрофон: выкл", "Mic muted")) : (I18n.t("Микрофон: ", "Microphone: ") + vol + "%"), value: vol, muted: muted }, root.hostPanel?.screen)
    }

    // ControlCenter tracks the default source and sink once for all bars.
    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: Math.round(4 * FontConfig.scale)

        // МИКРОФОН
        Item {
            width: micChip.implicitWidth
            height: micChip.implicitHeight
            Accessible.role: Accessible.Button
            Accessible.name: I18n.t("Микрофон", "Microphone")
            Accessible.description: micChip.text
            Accessible.onPressAction: if (root.popup) root.popup.toggleFromBar(root.hostPanel?.screen)

            BarStatusChip {
                id: micChip
                anchors.centerIn: parent
                icon: root.sourceAudio?.muted ? "󰍭" : "󰍬"
                text: root.sourceAudio ? Math.round(root.sourceAudio.volume * 100) + "%" : "—"
                reserveText: "100%"
                tone: !root.sourceAudio ? Theme.fgMuted : root.sourceAudio.muted ? Theme.red
                    : MicrophoneActivity.inUse ? Theme.green : Theme.fg
                hovered: micArea.containsMouse || root.popupHere
                pressed: micArea.pressed
            }

            BarHint {
                hovered: micArea.containsMouse && !micArea.pressed && !root.popupHere
                label: !root.sourceAudio ? I18n.t("Нет устройства ввода", "No input device")
                    : (MicrophoneActivity.inUse ? I18n.t("Микрофон используется", "Microphone in use") : I18n.t("Микрофон", "Microphone"))
                    + I18n.t(" · правая кнопка — звук вкл/выкл", " · right-click to toggle mute")
            }
            MouseArea {
                id: micArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) {
                        if (root.sourceAudio) {
                            let newMuted = !root.sourceAudio.muted
                            root.sourceAudio.muted = newMuted
                            root.showSourceOsd(newMuted)
                        }
                        return
                    }
                    if (root.popup) root.popup.toggleFromBar(root.hostPanel?.screen)
                }

                onWheel: (wheel) => {
                    if (!root.sourceAudio || !wheel.angleDelta.y) { wheel.accepted = false; return }
                    const step = 0.05
                    if (wheel.angleDelta.y > 0) {
                        root.sourceAudio.volume = Math.min(1.0, root.sourceAudio.volume + step)
                    } else {
                        root.sourceAudio.volume = Math.max(0.0, root.sourceAudio.volume - step)
                    }
                    root.showSourceOsd()
                }
            }
        }

        // ЗВУК
        Item {
            width: volChip.implicitWidth
            height: volChip.implicitHeight
            Accessible.role: Accessible.Button
            Accessible.name: I18n.t("Громкость", "Volume")
            Accessible.description: volChip.text
            Accessible.onPressAction: if (root.popup) root.popup.toggleFromBar(root.hostPanel?.screen)

            BarStatusChip {
                id: volChip
                anchors.centerIn: parent
                icon: !root.sinkAudio ? "󰕾" : root.sinkAudio.muted ? "󰝟"
                      : root.sinkAudio.volume < 0.3 ? "󰕿" : root.sinkAudio.volume < 0.7 ? "󰖀" : "󰕾"
                text: root.sinkAudio ? Math.round(root.sinkAudio.volume * 100) + "%" : "—"
                reserveText: "100%"
                tone: !root.sinkAudio ? Theme.fgMuted : root.sinkAudio.muted ? Theme.red : Theme.accent
                hovered: volArea.containsMouse || root.popupHere
                pressed: volArea.pressed
            }

            BarHint {
                hovered: volArea.containsMouse && !volArea.pressed && !root.popupHere
                label: root.sinkAudio ? I18n.t("Громкость · колесо — уровень, правая кнопка — звук вкл/выкл", "Volume · scroll to adjust, right-click to toggle mute")
                    : I18n.t("Нет устройства вывода", "No output device")
            }
            MouseArea {
                id: volArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) {
                        if (root.sinkAudio) root.sinkAudio.muted = !root.sinkAudio.muted
                        root.showSinkOsd()
                        return
                    }
                    if (root.popup) root.popup.toggleFromBar(root.hostPanel?.screen)
                }

                onWheel: (wheel) => {
                    if (!root.sinkAudio || !wheel.angleDelta.y) { wheel.accepted = false; return }
                    const step = 0.05
                    if (wheel.angleDelta.y > 0) {
                        root.sinkAudio.volume = Math.min(1.0, root.sinkAudio.volume + step)
                    } else {
                        root.sinkAudio.volume = Math.max(0.0, root.sinkAudio.volume - step)
                    }
                    root.showSinkOsd()
                }
            }
        }
    }
}
