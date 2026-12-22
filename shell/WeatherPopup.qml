import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: root
    readonly property string barEdge: BarConfig.edgeOn(root.screen)
    readonly property int barInset: barEdge ? BarConfig.panelThickness : 0
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    visible: false
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-weather"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? popupBox : null; radius: popupBox.radius }
    }

    property var weatherModule: null

    IpcHandler {
        target: "weather"
        function toggle(): void { root.visible = !root.visible }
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

    GlassSurface {
        id: popupBox
        x: root.barEdge === "left" ? root.barInset + 8 : root.barEdge === "right" ? parent.width - width - root.barInset - 8 : (parent.width - width) / 2
        width: 360
        radius: 16
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        opacity: root.visible ? 1 : 0
        scale: root.visible ? 1 : 0.97
        transformOrigin: Item.Top
        animateColor: true
        implicitHeight: contentCol.implicitHeight + 32

        y: (root.barEdge === "left" || root.barEdge === "right") ? Math.max(8, (parent.height - height) / 2) : root.barEdge === "bottom" ? (root.visible ? parent.height - height - root.barInset - 8 : parent.height + 20) : (root.visible ? root.barInset + 4 : -height - 20)

        Behavior on y { NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionEnter } }
        Behavior on scale { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "󰖐"
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((16) * FontConfig.scale)}

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Погода", "Weather")
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((15) * FontConfig.scale)
                    font.bold: true
                    elide: Text.ElideRight
                }

                Rectangle {
                    implicitWidth: 28; implicitHeight: 28; radius: 8
                    color: refreshArea.containsMouse ? Theme.chipFill : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                    Text {
                        anchors.centerIn: parent
                        text: (root.weatherModule && root.weatherModule.loading) ? "󰑓" : "󰑐"
                        color: refreshArea.containsMouse ? Theme.accent : Theme.fgMuted
                        font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                    MouseArea {
                        id: refreshArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (root.weatherModule) root.weatherModule.refresh() }
                    }
                }

                Rectangle {
                    implicitWidth: 28; implicitHeight: 28; radius: 8
                    color: closeArea.containsMouse ? Theme.chipFill : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: closeArea.containsMouse ? Theme.red : Theme.fgMuted
                        font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.visible = false
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                radius: 14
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
                            color: Theme.accent
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((30) * FontConfig.scale)}
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: root.weatherModule ? root.infoValue(root.weatherModule.weatherText) : "--"
                            color: Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((28) * FontConfig.scale)
                            font.bold: true
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.weatherModule && root.weatherModule.condition !== "" ? root.weatherModule.condition : I18n.t("Нет данных о погоде", "No weather data")
                            color: Theme.fgMuted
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
                columns: 2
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
                        Layout.preferredHeight: 58
                        radius: 12
                        color: Theme.chipFill
                        border.color: Theme.chipFillHover
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 8

                            Text {
                                text: weatherTile.modelData.icon
                                color: Theme.accent
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((15) * FontConfig.scale)}

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    text: weatherTile.modelData.label
                                    color: Theme.fgMuted
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((10) * FontConfig.scale)}

                                Text {
                                    Layout.fillWidth: true
                                    text: weatherTile.modelData.value
                                    color: Theme.fg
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
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: root.weatherModule && root.weatherModule.loading ? I18n.t("Обновление...", "Updating…") : (I18n.t("Обновлено: ", "Updated: ") + root.updatedText())
                    color: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((10) * FontConfig.scale)
                    elide: Text.ElideRight
                }

                Text {
                    visible: root.weatherModule && root.weatherModule.city !== ""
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
