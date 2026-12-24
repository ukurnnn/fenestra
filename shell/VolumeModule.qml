import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Item {
    id: root
    implicitWidth: contentRow.implicitWidth + 8
    implicitHeight: 24

    property var popup: null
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
        root.osd.showOsd({ kind: "volume", icon: icon, label: muted ? (I18n.t("Звук: ", "Sound: ") + vol + I18n.t("% (выкл)", "% (muted)")) : (I18n.t("Громкость: ", "Volume: ") + vol + "%"), value: vol, muted: muted })
    }

    function showSourceOsd(mutedOverride) {
        if (!root.osd || !root.sourceAudio) return
        var muted = (mutedOverride !== undefined) ? mutedOverride : root.sourceAudio.muted
        var vol = Math.round(root.sourceAudio.volume * 100)
        var icon = muted ? "󰍭" : "󰍬"
        root.osd.showOsd({ kind: "microphone", icon: icon, label: muted ? (I18n.t("Микрофон: выкл", "Mic muted")) : (I18n.t("Микрофон: ", "Microphone: ") + vol + "%"), value: vol, muted: muted })
    }

    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 10

        // МИКРОФОН
        Item {
            width: micRow.implicitWidth + 4
            height: 24

            Row {
                id: micRow
                anchors.centerIn: parent
                spacing: 2
                Text {
                    id: micText
                    text: {
                        if (!root.sourceAudio) return "󰍬 ---"
                        if (root.sourceAudio.muted) return "󰍭 " + Math.round(root.sourceAudio.volume * 100) + "%"
                        return "󰍬 " + Math.round(root.sourceAudio.volume * 100) + "%"
                    }
                    color: (micArea.containsMouse || (root.popup && root.popup.visible)) ? Theme.barStatusInk(Theme.yellow) : (root.sourceAudio && root.sourceAudio.muted ? Theme.barStatusInk(Theme.red) : Theme.fg)
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((15) * FontConfig.scale)
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                }
                Rectangle {
                    visible: !!(root.sourceAudio && !root.sourceAudio.muted)
                    width: 6; height: 6; radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.green
                }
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
                    if (root.popup) root.popup.toggleFromBar()
                }

                onWheel: (wheel) => {
                    if (!root.sourceAudio) return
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
            width: volText.implicitWidth + 4
            height: 24

            Text {
                id: volText
                anchors.centerIn: parent
                text: {
                    if (!root.sinkAudio) return "󰕾 ---"
                    if (root.sinkAudio.muted) return "󰝟 " + Math.round(root.sinkAudio.volume * 100) + "%"
                    if (root.sinkAudio.volume < 0.3) return "󰕿 " + Math.round(root.sinkAudio.volume * 100) + "%"
                    if (root.sinkAudio.volume < 0.7) return "󰖀 " + Math.round(root.sinkAudio.volume * 100) + "%"
                    return "󰕾 " + Math.round(root.sinkAudio.volume * 100) + "%"
                }
                color: (volArea.containsMouse || (root.popup && root.popup.visible)) ? Theme.barStatusInk(Theme.yellow) : Theme.fg
                font.family: FontConfig.family
                font.pixelSize: Math.round((15) * FontConfig.scale)
                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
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
                    if (root.popup) root.popup.toggleFromBar()
                }

                onWheel: (wheel) => {
                    if (!root.sinkAudio) return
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
