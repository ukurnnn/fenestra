pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

ColumnLayout {
    id: btPage
    property var cc: null
    anchors.fill: parent
    spacing: 10

    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: btPage
        groups: [[powerButton, scanButton, refreshButton], btList]
        listView: btList
    }
    readonly property real contentHeight: header.implicitHeight + 24 + spacing
        + Math.max(emptyState.visible ? emptyState.implicitHeight + 24 : 0, btList.contentHeight)
    readonly property bool available: BluetoothService.available
    readonly property bool powered: BluetoothService.powered
    readonly property bool scanning: BluetoothService.scanning
    readonly property bool busy: BluetoothService.busy

    component Label: Text {
        color: Theme.fg
        textFormat: Text.PlainText
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        wrapMode: Text.Wrap
    }

    Rectangle {
        id: card
        Layout.fillWidth: true
        implicitHeight: header.implicitHeight + 24
        radius: Theme.tileRadius
        color: Theme.tileFill(false, false)
        border.color: Theme.chipFillHover

        ColumnLayout {
            id: header
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    Layout.preferredWidth: Math.round(48 * FontConfig.scale)
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: Math.min(width / 2, Theme.tileRadius)
                    color: btPage.powered ? Theme.tileSelectedFill : Theme.tileFill(false, false)
                    Label {
                        anchors.centerIn: parent
                        text: btPage.powered ? "󰂯" : "󰂲"
                        font.pixelSize: Math.round(25 * FontConfig.scale)
                        color: btPage.powered ? Theme.tileSelectedInk : Theme.tileInk(false, false, false, parent.color)
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    spacing: 3
                    Label {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: I18n.t("Адаптер Bluetooth", "Bluetooth adapter")
                        color: Theme.tileInk(false, false, false, card.color)
                        font.pixelSize: Math.round(17 * FontConfig.scale)
                        font.weight: Font.DemiBold
                    }
                    Label {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: BluetoothService.statusMessage
                        color: Theme.tileInk(false, false, true, card.color)
                        font.pixelSize: Math.round(11 * FontConfig.scale)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                CCTile {
                    id: powerButton
                    objectName: "cc-bt-power"
                    Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 1
                    Layout.preferredHeight: Math.max(66, 54 * FontConfig.scale)
                    icon: btPage.powered ? "󰂯" : "󰂲"
                    text: btPage.powered ? I18n.t("Выключить", "Turn off") : I18n.t("Включить", "Turn on")
                    active: btPage.powered
                    enabled: btPage.available && !btPage.busy
                    keyboardFocused: btPage.gridNavigation.focused && btPage.cc.contentFocusIndex === 0
                    onClicked: BluetoothService.togglePower()
                }
                CCTile {
                    id: scanButton
                    objectName: "cc-bt-scan"
                    Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 1
                    Layout.preferredHeight: powerButton.height
                    icon: btPage.scanning ? "󰑓" : "󰂰"
                    text: btPage.scanning ? I18n.t("Остановить", "Stop") : I18n.t("Поиск", "Scan")
                    enabled: btPage.available && btPage.powered && (!btPage.busy || btPage.scanning)
                    active: btPage.scanning
                    keyboardFocused: btPage.gridNavigation.focused && btPage.cc.contentFocusIndex === 1
                    onClicked: BluetoothService.toggleScan()
                }
                CCTile {
                    id: refreshButton
                    objectName: "cc-bt-refresh"
                    Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 1
                    Layout.preferredHeight: powerButton.height
                    icon: "󰑐"
                    text: I18n.t("Обновить", "Refresh")
                    keyboardFocused: btPage.gridNavigation.focused && btPage.cc.contentFocusIndex === 2
                    onClicked: { BluetoothService.refresh(); BluetoothService.refreshDevices() }
                }
            }
        }
    }

    ListView {
        id: btList
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: emptyState.visible ? emptyState.implicitHeight + 24 : 0
        clip: true
        spacing: 6
        model: btPage.available && btPage.powered ? BluetoothService.devices || [] : []
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: deviceRow
            required property var modelData
            required property int index
            objectName: "cc-bt-device-" + index
            width: ListView.view.width
            height: Math.max(58, row.implicitHeight + 20)
            radius: Theme.tileRadius
            enabled: btPage.available && btPage.powered && !btPage.busy
            readonly property bool connected: modelData.connected
            readonly property bool selected: btPage.gridNavigation.isFocused(btList, index)
            readonly property string deviceName: modelData.name || modelData.mac
            readonly property string actionText: connected ? I18n.t("Отключить", "Disconnect")
                : modelData.paired ? I18n.t("Подключить", "Connect") : I18n.t("Сопрячь", "Pair")
            readonly property color ink: Theme.tileInk(false, pointer.containsMouse && enabled, false, color)
            readonly property color detailInk: Theme.tileInk(false, pointer.containsMouse && enabled, true, color)
            color: Theme.tileFill(false, pointer.containsMouse && enabled)
            border.color: selected ? Theme.controlFocusInk(color, ink) : connected ? Theme.accent : Theme.chipFillHover
            border.width: selected ? Theme.focusWidth : 1
            opacity: enabled ? 1 : Theme.disabledOpacity
            Accessible.role: Accessible.Button
            Accessible.name: deviceName
            Accessible.description: actionText
            Accessible.onPressAction: deviceRow.activate()
            function activate() {
                if (!enabled) return
                if (connected) BluetoothService.disconnect(modelData.mac)
                else BluetoothService.connect(modelData.mac)
            }

            RowLayout {
                id: row
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10
                Rectangle {
                    Layout.preferredWidth: Math.round(34 * FontConfig.scale)
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: Math.min(Theme.tileRadius, width / 2)
                    color: deviceRow.connected ? Theme.tileSelectedFill : Theme.tileFill(false, false)
                    Label {
                        anchors.centerIn: parent
                        text: deviceRow.modelData.iconGlyph || "󰂯"
                        font.pixelSize: Math.round(18 * FontConfig.scale)
                        color: deviceRow.connected ? Theme.tileSelectedInk : Theme.tileInk(false, false, false, parent.color)
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    spacing: 3
                    Label {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: deviceRow.deviceName
                        color: deviceRow.ink
                        font.bold: true
                    }
                    Label {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: (deviceRow.connected ? I18n.t("Подключено", "Connected") : deviceRow.modelData.paired ? I18n.t("Сопряжено", "Paired") : I18n.t("Найдено", "Found"))
                              + (deviceRow.modelData.battery >= 0 ? " · " + deviceRow.modelData.battery + "%" : "")
                        color: deviceRow.detailInk
                        font.pixelSize: Math.round(11 * FontConfig.scale)
                    }
                }
                Label {
                    Layout.maximumWidth: Math.max(50, deviceRow.width * 0.32)
                    text: deviceRow.actionText
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                    font.weight: Font.DemiBold
                    color: Theme.glassEnabled ? deviceRow.ink : Theme.readableInk(deviceRow.connected ? Theme.red : Theme.accent, deviceRow.color)
                }
            }

            MouseArea {
                id: pointer
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: deviceRow.activate()
            }
        }

        StatusMessage {
            id: emptyState
            anchors.centerIn: parent
            width: Math.max(0, parent.width - 24)
            visible: !btList.count
            icon: btPage.scanning ? "" : "󰂲"
            kind: btPage.scanning || BluetoothService.controllerState === "checking" ? "info" : "empty"
            title: BluetoothService.controllerState === "checking" ? I18n.t("Определение адаптера…", "Detecting adapter…")
                : !btPage.available ? I18n.t("Нет доступного адаптера", "No available adapter")
                : !btPage.powered ? I18n.t("Bluetooth выключен", "Bluetooth is off")
                : btPage.scanning ? I18n.t("Идёт поиск устройств…", "Scanning for devices…")
                : I18n.t("Нет устройств", "No devices")
            hint: !btPage.available ? I18n.t("Проверьте состояние выше и повторите проверку.", "Check the status above and try refreshing.")
                : !btPage.powered ? I18n.t("Включите Bluetooth, чтобы подключить устройство.", "Turn on Bluetooth to connect a device.")
                : !btPage.scanning ? I18n.t("Запустите поиск и включите видимость устройства.", "Scan for devices and make sure the device is discoverable.") : ""
        }
    }
}
