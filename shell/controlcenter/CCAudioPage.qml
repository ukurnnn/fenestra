pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "sound" as SoundPage
import ".."
import "../audio" as AudioWidgets
import "../menuparts" as PopupParts

Flickable {
    id: soundPage
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: soundPage
        groups: [media.actions, soundPage.cc?.sinkAudio ? [output.levelControl] : [], output.routeRepeater,
                 soundPage.cc?.sourceAudio ? [input.levelControl] : [], input.routeRepeater, [openPanel], streams]
    }
    readonly property var focusedItem: gridNavigation.focused ? gridNavigation.itemAt(cc.contentFocusIndex) : null
    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: body.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: body
        width: soundPage.width
        spacing: CCDesign.inset
        SoundPage.MediaHero {
            id: media
            width: parent.width; height: implicitHeight
            cc: soundPage.cc; focusedItem: soundPage.focusedItem
        }
        AudioWidgets.AudioAvailability {
            width: parent.width
            hasEndpoints: !!soundPage.cc && (!!soundPage.cc.sink || !!soundPage.cc.source || output.devices.length > 0 || input.devices.length > 0)
        }
        SoundPage.Endpoint {
            id: output
            objectName: "cc-output"
            width: parent.width; height: implicitHeight
            visible: !!audio || devices.length > 0
            kind: "volume"; heading: I18n.t("Вывод звука", "Sound output")
            routeHeading: I18n.t("Устройство вывода", "Output device")
            accent: Theme.accent; focusedItem: soundPage.focusedItem
            audio: soundPage.cc?.sinkAudio ?? null; currentNode: soundPage.cc?.sink ?? null
            devices: soundPage.cc?.outputNodes() ?? []; labelFor: node => soundPage.cc.nodeName(node)
            onChoose: node => soundPage.cc.setDefaultSink(node)
        }
        // A headset battery is optional telemetry, not a PipeWire volume.
        Repeater {
            id: batteries
            model: soundPage.cc?.headphoneBatteries ?? []
            delegate: RowLayout {
                id: batteryRow
                required property var modelData
                required property int index
                objectName: "cc-battery-" + index
                width: body.width
                spacing: 7
                Text {
                    text: soundPage.cc.batteryIcon(batteryRow.modelData.percent)
                    color: Theme.readableInk(soundPage.cc.batteryColor(batteryRow.modelData.percent), Theme.bg)
                    font.family: FontConfig.family; font.pixelSize: Math.round(14 * FontConfig.scale)
                }
                Text {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: I18n.t("Заряд: ", "Battery: ") + batteryRow.modelData.name
                    textFormat: Text.PlainText; wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    color: Theme.fgMuted; font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                }
                Text {
                    text: batteryRow.modelData.percent + "%"
                    color: Theme.fg; font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                }
            }
        }
        SoundPage.Endpoint {
            id: input
            objectName: "cc-input"
            width: parent.width; height: implicitHeight
            visible: !!audio || devices.length > 0
            kind: "microphone"; heading: I18n.t("Микрофон", "Microphone")
            routeHeading: I18n.t("Устройство ввода", "Input device")
            accent: Theme.green; focusedItem: soundPage.focusedItem
            audio: soundPage.cc?.sourceAudio ?? null; currentNode: soundPage.cc?.source ?? null
            devices: soundPage.cc?.inputNodes() ?? []; labelFor: node => soundPage.cc.nodeName(node)
            onChoose: node => soundPage.cc.setDefaultSource(node)
        }
        Rectangle {
            width: parent.width; height: mixer.implicitHeight + 24
            radius: CCDesign.groupRadius; color: Theme.glassCard
            Column {
                id: mixer
                x: 12; y: 12; width: parent.width - 24; spacing: 5
                RowLayout {
                    width: parent.width; spacing: 8
                    Text {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: I18n.t("Громкость приложений", "Application volume")
                        textFormat: Text.PlainText; color: Theme.fg; wrapMode: Text.Wrap
                        font.family: FontConfig.family; font.weight: Font.DemiBold; font.pixelSize: Math.round(13 * FontConfig.scale)
                    }
                    Rectangle {
                        id: openPanel
                        objectName: "cc-open-panel"
                        implicitWidth: openLabel.implicitWidth + 18
                        implicitHeight: Math.max(32, openLabel.implicitHeight + 10)
                        radius: CCDesign.rowRadius; color: hover.containsMouse ? Theme.accent2 : Theme.tileSelectedFill
                        border.width: soundPage.focusedItem === openPanel ? Theme.focusWidth : 0
                        border.color: Theme.accent2
                        function activate() { soundPage.cc.openAndClose(soundPage.cc.audioPopup) }
                        Text {
                            id: openLabel
                            anchors.centerIn: parent
                            text: I18n.t("Панель звука", "Sound panel")
                            color: Theme.readableInk(Theme.fg, openPanel.color)
                            font.family: FontConfig.family; font.pixelSize: Math.round(11 * FontConfig.scale)
                        }
                        PopupParts.BarPopupAction {
                            id: hover
                            label: I18n.t("Открыть панель звука", "Open sound panel")
                            onTriggered: openPanel.activate()
                        }
                    }
                }
                Text {
                    width: parent.width
                    visible: streams.count === 0
                    text: I18n.t("Здесь появятся приложения, которые воспроизводят звук.", "Apps appear here when they play audio.")
                    textFormat: Text.PlainText; color: Theme.fgMuted; wrapMode: Text.Wrap
                    font.family: FontConfig.family; font.pixelSize: Math.round(12 * FontConfig.scale)
                }
                Repeater {
                    id: streams
                    model: soundPage.cc?.streamNodes() ?? []
                    delegate: AudioWidgets.StreamControl {
                        required property var modelData
                        required property int index
                        width: mixer.width; height: implicitHeight
                        node: modelData; label: soundPage.cc.streamLabel(modelData)
                        keyboardFocused: soundPage.gridNavigation.isFocused(streams, index)
                    }
                }
            }
        }

    }
}
