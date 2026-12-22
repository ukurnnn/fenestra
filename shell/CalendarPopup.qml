pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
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
    WlrLayershell.namespace: "quickshell-calendar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? calendarBox : null; radius: calendarBox.radius }
    }

    property date viewDate: new Date()
    property date today: new Date()
    property var weatherModule: null

    function weatherReady() {
        if (!weatherModule) return false
        var t = weatherModule.weatherText
        return t && t !== "" && t !== "--" && t !== "N/A"
    }

    function weatherLabel() {
        if (!weatherReady()) return I18n.t("Нет данных о погоде", "No weather data")
        var t = weatherModule.weatherText
        var c = weatherModule.condition || ""
        return (c !== "" ? c + " · " : "") + t
    }

    function refreshWeatherIfStale() {
        if (!weatherModule) return
        if (!weatherModule.lastUpdated || (Date.now() - weatherModule.lastUpdated > 10 * 60 * 1000))
            weatherModule.refresh()
    }

    function weatherIcon(cond) {
        if (weatherModule && typeof weatherModule.weatherIcon === "function")
            return weatherModule.weatherIcon(cond)
        return "󰖐"
    }

    readonly property var monthNames: I18n.months
    readonly property var dayNames: I18n.weekdaysShort

    function refreshToday() {
        root.today = new Date()
    }

    function todayLabel() {
        return I18n.dateFull(root.today)
    }

    function firstWeekday(year, month) {
        var d = new Date(year, month, 1).getDay()
        return (d + 6) % 7
    }

    function daysInMonth(year, month) {
        return new Date(year, month + 1, 0).getDate()
    }

    function isToday(day) {
        return day === today.getDate()
            && viewDate.getMonth() === today.getMonth()
            && viewDate.getFullYear() === today.getFullYear()
    }

    function prevMonth() {
        var d = new Date(viewDate.getFullYear(), viewDate.getMonth() - 1, 1)
        viewDate = d
    }

    function nextMonth() {
        var d = new Date(viewDate.getFullYear(), viewDate.getMonth() + 1, 1)
        viewDate = d
    }

    function goToday() {
        refreshToday()
        viewDate = new Date(today.getFullYear(), today.getMonth(), 1)
    }

    onVisibleChanged: {
        if (visible) {
            root.refreshToday()
            root.viewDate = new Date(root.today.getFullYear(), root.today.getMonth(), 1)
            root.refreshWeatherIfStale()
        }
    }

    IpcHandler {
        target: "calendar"
        function toggle(): void { root.visible = !root.visible }
    }

    CloseHandler {
        target: root
    }

    GlassSurface {
        id: calendarBox
        x: root.barEdge === "left" ? root.barInset + 8 : root.barEdge === "right" ? parent.width - width - root.barInset - 8 : (parent.width - width) / 2
        width: 336
        height: 420
        radius: 16
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        opacity: root.visible ? 1 : 0
        scale: root.visible ? 1 : 0.97
        transformOrigin: Item.Top
        animateColor: true

        y: (root.barEdge === "left" || root.barEdge === "right") ? Math.max(8, (parent.height - height) / 2) : root.barEdge === "bottom" ? (root.visible ? parent.height - height - root.barInset - 8 : parent.height + 20) : (root.visible ? root.barInset + 4 : -height - 20)

        Behavior on y {
            NumberAnimation {
                duration: Theme.motionLayout
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity { NumberAnimation { duration: Theme.motionEnter } }
        Behavior on scale { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "󰃭"
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((16) * FontConfig.scale)}

                Text {
                    Layout.fillWidth: true
                    text: root.monthNames[root.viewDate.getMonth()] + " " + root.viewDate.getFullYear()
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((15) * FontConfig.scale)
                    font.bold: true
                    elide: Text.ElideRight
                }

                Rectangle {
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: 8
                    color: prevArea.containsMouse ? Theme.chipFill : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "󰅁"
                        color: prevArea.containsMouse ? Theme.accent : Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)}

                    MouseArea {
                        id: prevArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.prevMonth()
                    }
                }

                Rectangle {
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: 8
                    color: nextArea.containsMouse ? Theme.chipFill : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: "󰅂"
                        color: nextArea.containsMouse ? Theme.accent : Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)}

                    MouseArea {
                        id: nextArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.nextMonth()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.todayLabel()
                color: Theme.fgMuted
                font.family: FontConfig.family
                font.pixelSize: Math.round((11) * FontConfig.scale)
                elide: Text.ElideRight
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 7
                columnSpacing: 2
                rowSpacing: 4

                Repeater {
                    model: root.dayNames

                    delegate: Text {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: index >= 5 ? Theme.accent : Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((11) * FontConfig.scale)
                        font.bold: true
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 7
                columnSpacing: 2
                rowSpacing: 2

                Repeater {
                    model: root.firstWeekday(root.viewDate.getFullYear(), root.viewDate.getMonth())

                    delegate: Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                    }
                }

                Repeater {
                    model: root.daysInMonth(root.viewDate.getFullYear(), root.viewDate.getMonth())

                    delegate: Rectangle {
                        required property int index
                        property int dayNum: index + 1
                        property bool isCurrentDay: root.isToday(dayNum)

                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 8
                        color: isCurrentDay ? Theme.emphasis(true, false, false) : (dayArea.containsMouse ? Theme.chipFill : "transparent")

                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                        Text {
                            anchors.centerIn: parent
                            text: parent.dayNum
                            color: parent.isCurrentDay ? Theme.accentInk : Theme.fg
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((13) * FontConfig.scale)
                            font.bold: parent.isCurrentDay
                        }

                        MouseArea {
                            id: dayArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 10
                color: Theme.chipFill

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        text: root.weatherIcon(root.weatherModule ? root.weatherModule.condition : "")
                        color: Theme.accent
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)}

                    Text {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        text: root.weatherLabel()
                        color: root.weatherReady() ? Theme.fg : Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((12) * FontConfig.scale)
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: root.weatherModule !== null && root.weatherModule.loading
                        text: "󰑓"
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((13) * FontConfig.scale)}
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 120
                Layout.preferredHeight: 30
                radius: 8
                color: todayArea.containsMouse ? Theme.hoverButton() : Theme.chipFill
                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                Text {
                    anchors.centerIn: parent
                    text: I18n.t("Сегодня", "Today")
                    color: todayArea.containsMouse ? Theme.accentInk : Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((12) * FontConfig.scale)}

                MouseArea {
                    id: todayArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.goToday()
                }
            }
        }
    }
}
