pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

Flickable {
    id: pageNetwork
    property var cc: null
    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: body.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    readonly property bool connected: !!cc && cc.netConnType !== "none"
    readonly property bool wireless: cc?.netConnType === "wifi"
    readonly property bool busy: cc?.netActionBusy ?? false
    readonly property bool scanning: cc?.netScanning ?? false
    readonly property var networks: cc?.netWifiNetworks ?? []
    // nmcli's active connection name can differ from its Wi-Fi SSID. Only
    // attach scan-derived security to the matching active connection.
    readonly property var currentNetwork: wireless ? networks.find(net => net.inUse
        && (net.ssid === cc.netSsid || net.savedName === cc.netSsid)) ?? null : null
    readonly property string connectionName: connected
        ? wireless ? currentNetwork?.ssid || cc.netSsid || "Wi-Fi"
            : cc.netConnType === "ethernet" ? "Ethernet" : cc.netSsid || I18n.t("Сеть", "Network")
        : I18n.t("Нет подключения", "Not connected")
    readonly property string connectionState: connected ? I18n.t("Подключено", "Connected")
        : !cc?.netWifiEnabled ? I18n.t("Wi-Fi выключен", "Wi-Fi is off")
        : scanning ? I18n.t("Поиск сетей…", "Scanning…") : I18n.t("Не подключено", "Disconnected")
    readonly property string connectionIcon: connected
        ? wireless ? cc.netSignalIcon(cc.netSignal) : "󰈀"
        : "󰖪"

    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageNetwork
        groups: {
            const result = []
            const controls = [refreshButton, openButton]
            if (forgetButton.visible) controls.push(forgetButton)
            for (let i = 0; i < controls.length; i += commands.columns)
                result.push(controls.slice(i, i + commands.columns))
            if (errorCard.visible) result.push([dismissError])
            result.push([hiddenButton], wifiRows)
            return result
        }
    }

    function focused(item) {
        return gridNavigation.focused && gridNavigation.itemAt(cc.contentFocusIndex) === item
    }
    function signalText(value) {
        if (value < 0 || !Number.isFinite(value)) return I18n.t("Нет данных", "Unavailable")
        const strength = value >= 75 ? I18n.t("Отличный", "Excellent")
            : value >= 50 ? I18n.t("Хороший", "Good")
            : value >= 25 ? I18n.t("Средний", "Fair") : I18n.t("Слабый", "Weak")
        return strength + " · " + value + "%"
    }
    function securityText(net) {
        if (!net) return I18n.t("Не определена", "Unknown")
        return cc.isOpenWifi(net) ? I18n.t("Открытая", "Open") : net.security
    }

    component Label: Text {
        textFormat: Text.PlainText
        color: Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        wrapMode: Text.Wrap
    }

    component Action: Rectangle {
        id: action
        property string label: ""
        property string glyph: ""
        property bool danger: false
        property bool prominent: false
        property bool keyFocused: pageNetwork.focused(action)
        readonly property color ink: prominent ? Theme.readableInk(Theme.bg, color) : Theme.tileInk(false, hit.containsMouse, false, color)
        signal invoked()
        function activate() { if (visible && enabled) invoked() }

        implicitHeight: Math.max(38, actionRow.implicitHeight + 14)
        implicitWidth: actionRow.implicitWidth + 18
        radius: Theme.materialActive && prominent ? height / 2 : CCDesign.rowRadius
        color: prominent ? (hit.containsMouse ? Theme.accent2 : Theme.accent) : Theme.tileFill(false, hit.containsMouse && enabled)
        opacity: enabled ? 1 : Theme.disabledOpacity
        border.color: keyFocused ? Theme.controlFocusInk(color, ink) : Theme.chipFillHover
        border.width: keyFocused ? Theme.focusWidth : (Theme.materialActive ? 0 : 1)
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: activate()
        Behavior on color { enabled: !Theme.glassEnabled; ColorAnimation { duration: Theme.motionFeedback } }

        RowLayout {
            id: actionRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            spacing: 7

            Label {
                visible: action.glyph !== ""
                text: action.glyph
                color: action.danger && !Theme.glassEnabled && !hit.containsMouse
                    ? Theme.readableInk(Theme.red, action.color) : action.ink
                font.pixelSize: Math.round(16 * FontConfig.scale)
            }
            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: action.label
                color: action.ink
                font.weight: Font.DemiBold
                font.pixelSize: Math.round(11 * FontConfig.scale)
            }
        }
        MouseArea {
            id: hit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: action.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: action.activate()
        }
    }

    Column {
        id: body
        width: pageNetwork.width
        spacing: 10
        bottomPadding: 8

        Rectangle {
            id: hero
            objectName: "network-current"
            width: parent.width
            height: heroContent.implicitHeight + 28
            radius: CCDesign.groupRadius
            color: Theme.tileFill(false, false)
            border.color: Theme.chipFillHover
            readonly property color ink: Theme.tileInk(false, false, false, color)
            readonly property color detailInk: Theme.tileInk(false, false, true, color)

            ColumnLayout {
                id: heroContent
                width: parent.width - 28
                anchors.centerIn: parent
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: Math.round(48 * FontConfig.scale)
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: Math.min(width / 2, Theme.tileRadius)
                        color: pageNetwork.connected ? Theme.tileSelectedFill : Theme.tileFill(false, false)
                        Label {
                            anchors.centerIn: parent
                            text: pageNetwork.connectionIcon
                            font.pixelSize: Math.round(25 * FontConfig.scale)
                            color: pageNetwork.connected ? Theme.tileSelectedInk : hero.ink
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        spacing: 3
                        Label {
                            Layout.fillWidth: true
                            text: I18n.t("Текущее подключение", "Current connection")
                            color: hero.detailInk
                            font.pixelSize: Math.round(11 * FontConfig.scale)
                        }
                        Label {
                            objectName: "network-current-title"
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            text: pageNetwork.connectionName
                            color: hero.ink
                            font.weight: Font.DemiBold
                            font.pixelSize: CCDesign.titleSize
                            maximumLineCount: 2; elide: Text.ElideRight
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        }
                        Label {
                            objectName: "network-current-state"
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            visible: pageNetwork.connected || !pageNetwork.cc?.netWifiEnabled || pageNetwork.scanning
                            text: pageNetwork.connectionState
                            color: hero.detailInk
                            font.pixelSize: Math.round(11 * FontConfig.scale)
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    visible: pageNetwork.connected
                    Layout.preferredHeight: 1
                    color: hero.ink
                    opacity: 0.12
                }

                GridLayout {
                    id: details
                    Layout.fillWidth: true
                    visible: pageNetwork.connected
                    columns: 2
                    columnSpacing: 12
                    rowSpacing: 9
                    Repeater {
                        model: pageNetwork.connected ? [
                            ...(pageNetwork.wireless ? [
                                { key:"signal", title:I18n.t("Сигнал", "Signal"), value:pageNetwork.signalText(pageNetwork.cc.netSignal) },
                                { key:"security", title:I18n.t("Защита", "Security"), value:pageNetwork.securityText(pageNetwork.currentNetwork) }
                            ] : []),
                            { key:"interface", title:I18n.t("Интерфейс", "Interface"), value:pageNetwork.cc.netDevice || I18n.t("Не определён", "Unknown") },
                            // The existing status probe reports the system's
                            // first global IPv4 address, not a per-device IP.
                            { key:"address", title:I18n.t("IPv4 системы", "System IPv4"), value:pageNetwork.cc.netIpAddr || I18n.t("Нет данных", "Unavailable") }
                        ] : []
                        delegate: ColumnLayout {
                            required property var modelData
                            objectName: "network-current-" + modelData.key
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredWidth: 1
                            spacing: 2
                            Label {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: parent.modelData.title
                                color: hero.detailInk
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                            }
                            Label {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: parent.modelData.value
                                color: hero.ink
                                font.weight: Font.DemiBold
                                font.pixelSize: Math.round(12 * FontConfig.scale)
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            }
                        }
                    }
                }

                Label {
                    objectName: "network-operation"
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    visible: pageNetwork.busy
                    text: pageNetwork.cc?.netPendingText() ?? ""
                    color: hero.ink
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                }
            }
        }

        GridLayout {
            id: commands
            // Keep short commands a readable action row rather than stretching
            // them across the connection panel (or spanning a final singleton).
            columns: Math.max(1, Math.min(forgetButton.visible ? 3 : 2,
                Math.floor((parent.width + columnSpacing) / (Math.round(142 * FontConfig.scale) + columnSpacing))))
            width: Math.min(parent.width, columns * Math.round(176 * FontConfig.scale) + (columns - 1) * columnSpacing)
            columnSpacing: 6
            rowSpacing: 6

            Action {
                id: refreshButton
                prominent: true
                objectName: "network-refresh"
                Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 1
                Layout.fillHeight: true
                glyph: pageNetwork.scanning ? "󰑓" : "󰑐"
                label: pageNetwork.scanning ? I18n.t("Поиск…", "Scanning…") : I18n.t("Обновить", "Refresh")
                enabled: !pageNetwork.scanning && !pageNetwork.busy
                onInvoked: pageNetwork.cc.refreshNetwork()
            }
            Action {
                id: openButton
                objectName: "network-open-menu"
                Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 1
                Layout.fillHeight: true
                glyph: "󰒓"
                label: I18n.t("Меню сети", "Network menu")
                onInvoked: pageNetwork.cc.openAndClose(pageNetwork.cc.networkPopup)
            }
            Action {
                id: forgetButton
                objectName: "network-forget"
                visible: pageNetwork.wireless && !!pageNetwork.cc.netSsid
                enabled: !pageNetwork.busy
                Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 1
                Layout.fillHeight: true
                danger: true
                glyph: "󰆴"
                label: I18n.t("Забыть сеть", "Forget network")
                onInvoked: pageNetwork.cc.forgetCurrentNetwork()
            }
        }

        Rectangle {
            id: errorCard
            width: parent.width
            height: errorBody.implicitHeight + 20
            visible: !!pageNetwork.cc?.netActionError
            color: Theme.tileFill(false, false)
            radius: Theme.tileRadius
            border.color: Theme.red
            RowLayout {
                id: errorBody
                anchors.centerIn: parent
                width: parent.width - 20
                spacing: 8
                Label {
                    text: "󰅙"
                    color: Theme.glassEnabled ? Theme.tileInk(false, false, false, errorCard.color)
                        : Theme.readableInk(Theme.red, errorCard.color)
                    font.pixelSize: Math.round(18 * FontConfig.scale)
                }
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: pageNetwork.cc?.netActionError ?? ""
                    color: Theme.tileInk(false, false, false, errorCard.color)
                    font.pixelSize: Math.round(11 * FontConfig.scale)
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                }
                Action {
                    id: dismissError
                    objectName: "network-dismiss-error"
                    glyph: "󰅖"
                    label: I18n.t("Закрыть", "Dismiss")
                    Layout.maximumWidth: Math.max(60, parent.width * 0.34)
                    onInvoked: pageNetwork.cc.netActionError = ""
                }
            }
        }

        RowLayout {
            width: parent.width
            spacing: 8
            ColumnLayout {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                spacing: 2
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: I18n.t("Wi-Fi сети", "Wi-Fi networks")
                    color: pageNetwork.cc?.labelInk ?? Theme.fg
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.round(14 * FontConfig.scale)
                }
                Label {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: !pageNetwork.cc?.netWifiEnabled ? I18n.t("Wi-Fi выключен", "Wi-Fi is off")
                        : pageNetwork.scanning ? I18n.t("Поиск сетей…", "Scanning for networks…")
                        : I18n.t("Найдено: ", "Found: ") + pageNetwork.networks.length
                    color: pageNetwork.cc?.detailInk ?? Theme.fgMuted
                    font.pixelSize: Math.round(10 * FontConfig.scale)
                }
            }
            Action {
                id: hiddenButton
                objectName: "network-hidden"
                Layout.maximumWidth: parent.width * 0.52
                glyph: "󰐕"
                label: I18n.t("Скрытая сеть", "Hidden network")
                enabled: !!pageNetwork.cc?.netWifiEnabled && !pageNetwork.busy
                onInvoked: pageNetwork.cc.openWifiDialog("hidden", "")
            }
        }

        Column {
            width: parent.width
            spacing: 6
            Repeater {
                id: wifiRows
                model: pageNetwork.cc?.netWifiEnabled || pageNetwork.wireless ? pageNetwork.networks : []
                delegate: Rectangle {
                    id: networkRow
                    required property var modelData
                    required property int index
                    objectName: "cc-wifi-network-" + index
                    width: parent.width
                    height: Math.max(52, rowContent.implicitHeight + 2 * CCDesign.inset)
                    radius: CCDesign.rowRadius
                    enabled: !!pageNetwork.cc?.netWifiEnabled && !pageNetwork.busy
                    readonly property bool connected: modelData.inUse
                    readonly property bool pending: pageNetwork.busy && [modelData.ssid, modelData.savedName].includes(pageNetwork.cc.netPendingSsid)
                    readonly property bool open: pageNetwork.cc.isOpenWifi(modelData)
                    readonly property color ink: Theme.tileInk(false, rowMouse.containsMouse && enabled, false, color)
                    readonly property color detailInk: Theme.tileInk(false, rowMouse.containsMouse && enabled, true, color)
                    readonly property string actionText: pending ? pageNetwork.cc.netPendingText()
                        : connected ? I18n.t("Отключить", "Disconnect") : I18n.t("Подключить", "Connect")
                    color: connected || Theme.glassEnabled || rowMouse.containsMouse ? Theme.tileFill(false, rowMouse.containsMouse && enabled) : Theme.bg
                    border.color: pageNetwork.focused(networkRow) ? Theme.controlFocusInk(color, ink)
                        : connected ? Theme.accent : Theme.chipFillHover
                    border.width: pageNetwork.focused(networkRow) ? Theme.focusWidth : connected || !Theme.materialActive ? 1 : 0
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.ssid
                    Accessible.description: actionText
                    Accessible.onPressAction: activate()
                    function activate() { if (enabled) pageNetwork.cc.activateNetwork(modelData) }

                    RowLayout {
                        id: rowContent
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        spacing: 10

                        Rectangle {
                            Layout.preferredWidth: Math.round(34 * FontConfig.scale)
                            Layout.preferredHeight: Layout.preferredWidth
                            radius: Math.min(Theme.tileRadius, width / 2)
                            color: networkRow.connected ? Theme.tileSelectedFill : Theme.tileFill(false, false)
                            Label {
                                anchors.centerIn: parent
                                text: networkRow.pending ? "󰑓" : pageNetwork.cc.netSignalIcon(networkRow.modelData.signal)
                                color: networkRow.connected ? Theme.tileSelectedInk : Theme.tileInk(false, false, false, parent.color)
                                font.pixelSize: Math.round(18 * FontConfig.scale)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            spacing: 3
                            Label {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: networkRow.modelData.ssid
                                color: networkRow.ink
                                font.weight: Font.DemiBold
                                font.pixelSize: Math.round(13 * FontConfig.scale)
                                maximumLineCount: 2; elide: Text.ElideRight
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            }
                            Label {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: (networkRow.open ? "󰿆 " : "󰌾 ") + pageNetwork.securityText(networkRow.modelData)
                                      + (networkRow.connected ? I18n.t(" · Подключено", " · Connected")
                                      : networkRow.modelData.saved ? I18n.t(" · Сохранена", " · Saved") : "")
                                color: networkRow.detailInk
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            }
                        }
                        ColumnLayout {
                            id: rowActions
                            // Reserve the action's natural width before distributing
                            // spare space to arbitrary SSIDs; never split Connect.
                            Layout.maximumWidth: Math.max(75, networkRow.width * 0.36)
                            Layout.preferredWidth: Math.min(Layout.maximumWidth, Math.max(actionLabel.implicitWidth, signalLabel.implicitWidth))
                            Layout.minimumWidth: Layout.preferredWidth
                            spacing: 3
                            Label {
                                id: actionLabel
                                Layout.fillWidth: true
                                text: networkRow.actionText
                                color: networkRow.ink
                                font.weight: Font.DemiBold
                                font.pixelSize: Math.round(11 * FontConfig.scale)
                                horizontalAlignment: Text.AlignRight
                            }
                            Label {
                                id: signalLabel
                                Layout.fillWidth: true
                                visible: !networkRow.pending && networkRow.modelData.signal >= 0
                                text: networkRow.modelData.signal + "%"
                                color: networkRow.detailInk
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                                horizontalAlignment: Text.AlignRight
                            }
                        }
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: networkRow.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: networkRow.activate()
                    }
                }
            }
            StatusMessage {
                width: parent.width
                visible: !wifiRows.count
                kind: pageNetwork.scanning ? "info" : "empty"
                icon: pageNetwork.scanning ? "" : "󰖪"
                title: !pageNetwork.cc?.netWifiEnabled ? I18n.t("Wi-Fi выключен", "Wi-Fi is off")
                    : pageNetwork.scanning ? I18n.t("Поиск сетей…", "Scanning for networks…")
                    : I18n.t("Сети не найдены", "No networks found")
                hint: !pageNetwork.cc?.netWifiEnabled ? I18n.t("Включите Wi-Fi в быстрых настройках.", "Enable Wi-Fi in quick settings.")
                    : pageNetwork.scanning ? "" : I18n.t("Нажмите «Обновить», чтобы повторить поиск.", "Refresh to scan again.")
            }
        }
    }
}
