import QtQuick
import "menuparts" as PopupParts
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

BarPopupWindow {
    id: root
    interactionItem: popupBox
    interactionRadius: popupBox.effectiveRadius
    WlrLayershell.namespace: "quickshell-weather"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !root.nativeBackdropRequested && root.revealProgress > 0 ? popupBox : null; radius: popupBox.radius }
    }

    property var weatherModule: null
    readonly property bool hasForecast: !!weatherModule && weatherModule.lastUpdated > 0
    readonly property bool failed: !!weatherModule && weatherModule.lastRequestFailed === true

    IpcHandler {
        target: "weather"
        function toggle(): void { root.togglePanel() }
    }

    function weatherIcon(cond) {
        if (weatherModule && typeof weatherModule.weatherIcon === "function")
            return weatherModule.weatherIcon(cond)
        var c = (cond || "").toLowerCase()
        if (c.indexOf("thunder") !== -1 || c.indexOf("storm") !== -1) return "󰙾"
        if (c.indexOf("snow") !== -1 || c.indexOf("sleet") !== -1) return "󰖘"
        if (c.indexOf("rain") !== -1 || c.indexOf("drizzle") !== -1 || c.indexOf("shower") !== -1) return "󰖗"
        if (c.indexOf("fog") !== -1 || c.indexOf("mist") !== -1 || c.indexOf("haze") !== -1) return "󰖑"
        if (c.indexOf("partly") !== -1) return "󰖕"
        if (c.indexOf("cloud") !== -1 || c.indexOf("overcast") !== -1) return "󰖐"
        if (c.indexOf("sun") !== -1 || c.indexOf("clear") !== -1) return "󰖙"
        return "󰖐"
    }

    function updatedText() {
        if (!weatherModule || !weatherModule.lastUpdated) return I18n.t("нет данных", "no data")
        return Qt.formatDateTime(new Date(weatherModule.lastUpdated), "HH:mm")
    }

    function infoValue(v) {
        return v && v !== "" ? v : "—"
    }

    onVisibleChanged: {
        if (visible && weatherModule) {
            if (!weatherModule.lastUpdated || (Date.now() - weatherModule.lastUpdated > 10 * 60 * 1000))
                weatherModule.refresh()
        }
    }

    CloseHandler { target: root }

    BarPopupSurface {
        id: popupBox
        host: root
        readingSurface: true
        preferredWidth: 360
        preferredHeight: contentCol.implicitHeight + 2 * Theme.popupInset

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: forecastView
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            contentHeight: contentCol.implicitHeight
            contentWidth: width
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: contentCol
                width: forecastView.width
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "󰖐"
                        color: Theme.glassPanelAccentInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((16) * FontConfig.scale)}

                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Погода", "Weather")
                        color: Theme.glassPanelInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        implicitWidth: 32; implicitHeight: 32; radius: 8
                        color: refreshArea.containsMouse ? Theme.chipFill : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                        Text {
                            anchors.centerIn: parent
                            text: (root.weatherModule && root.weatherModule.loading) ? "󰑓" : "󰑐"
                            color: refreshArea.containsMouse ? Theme.accent : Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                        PopupParts.BarPopupAction {
                            label: I18n.t("Обновить погоду", "Refresh weather")
                            id: refreshArea
                            enabled: !!root.weatherModule && !root.weatherModule.loading
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onTriggered: { if (root.weatherModule) root.weatherModule.refresh() }
                        }
                    }

                    Rectangle {
                        implicitWidth: 32; implicitHeight: 32; radius: 8
                        color: closeArea.containsMouse ? Theme.chipFill : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            color: closeArea.containsMouse ? Theme.red : Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                        PopupParts.BarPopupAction {
                            label: I18n.t("Закрыть", "Close")
                            id: closeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onTriggered: root.dismiss()
                        }
                    }
                }

                StatusMessage {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    Layout.bottomMargin: 8
                    visible: !root.hasForecast
                    kind: root.weatherModule?.loading ? "info" : "empty"
                    icon: root.weatherModule?.loading ? "󰑐" : "󰖐"
                    title: root.weatherModule?.loading ? I18n.t("Получаем прогноз…", "Fetching forecast…")
                                                       : I18n.t("Нет данных о погоде", "No weather data")
                    hint: root.weatherModule && !root.weatherModule.loading ?
                              I18n.t("Проверьте соединение и обновите прогноз.", "Check your connection and refresh the forecast.") : ""
                }

                Rectangle {
                    Layout.fillWidth: true
                    visible: root.hasForecast
                    radius: Theme.tileRadius
                    color: Theme.chipFill
                    implicitHeight: mainInfo.implicitHeight + 24

                    RowLayout {
                        id: mainInfo
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: 12
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 64
                            Layout.preferredHeight: 64
                            radius: 16
                            color: Theme.chipFillHover

                            Text {
                                anchors.centerIn: parent
                                text: root.weatherIcon(root.weatherModule ? root.weatherModule.condition : "")
                                color: Theme.glassPanelAccentInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((30) * FontConfig.scale)}
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: root.weatherModule ? root.infoValue(root.weatherModule.weatherText) : "--"
                                color: Theme.glassPanelInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((28) * FontConfig.scale)
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: root.weatherModule && root.weatherModule.condition !== "" ? root.weatherModule.condition : I18n.t("Нет данных о погоде", "No weather data")
                                color: Theme.glassPanelMutedInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((13) * FontConfig.scale)
                                elide: Text.ElideRight
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                            }
                        }
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    visible: root.hasForecast
                    columns: forecastView.width >= 245 * Theme.popupWidthScale ? 2 : 1
                    uniformCellWidths: true
                    columnSpacing: 8
                    rowSpacing: 8

                    Repeater {
                        model: [
                            { icon: "󰖐", label: I18n.t("Ощущается", "Feels like"), value: root.weatherModule ? root.infoValue(root.weatherModule.feelsLike) : "—" },
                            { icon: "󰖌", label: I18n.t("Влажность", "Humidity"), value: root.weatherModule ? root.infoValue(root.weatherModule.humidity) : "—" },
                            { icon: "󰖝", label: I18n.t("Ветер", "Wind"), value: root.weatherModule ? root.infoValue(root.weatherModule.wind) : "—" },
                            { icon: "󰍎", label: I18n.t("Место", "Location"), value: root.weatherModule ? root.infoValue(root.weatherModule.location) : "—" }
                        ]

                        delegate: Rectangle {
                            id: weatherTile
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(58 * Theme.popupWidthScale)
                            radius: Theme.tileRadius
                            color: Theme.chipFill
                            border.color: Theme.chipFillHover
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                Text {
                                    text: weatherTile.modelData.icon
                                    color: Theme.glassPanelAccentInk
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((15) * FontConfig.scale)}

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: weatherTile.modelData.label
                                        color: Theme.glassPanelMutedInk
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((10) * FontConfig.scale)}

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: weatherTile.modelData.value
                                        color: Theme.glassPanelInk
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round((12) * FontConfig.scale)
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.hasForecast
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: root.weatherModule?.loading ? I18n.t("Обновление…", "Updating…")
                              : root.failed ? I18n.t("Не обновлено · ", "Refresh failed · ") + root.updatedText()
                                            : I18n.t("Обновлено: ", "Updated: ") + root.updatedText()
                        color: Theme.glassPanelMutedInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((10) * FontConfig.scale)
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: root.weatherModule && root.weatherModule.city !== ""
                        Layout.maximumWidth: forecastView.width * 0.4
                        textFormat: Text.PlainText
                        text: root.weatherModule ? root.weatherModule.city : ""
                        color: Theme.overlay
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((10) * FontConfig.scale)
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
