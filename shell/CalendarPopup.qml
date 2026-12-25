pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import "menuparts" as PopupParts
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

BarPopupWindow {
    id: root
    interactionItem: calendarBox
    interactionRadius: calendarBox.effectiveRadius
    WlrLayershell.namespace: "quickshell-calendar"

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !root.nativeBackdropRequested && root.revealProgress > 0 ? calendarBox : null; radius: calendarBox.radius }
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
        function toggle(): void { root.togglePanel() }
    }

    CloseHandler {
        target: root
    }

    BarPopupSurface {
        id: calendarBox
        host: root
        readingSurface: true
        focus: true
        Keys.onLeftPressed: root.prevMonth()
        Keys.onRightPressed: root.nextMonth()
        Keys.onPressed: event => { if (event.key === Qt.Key_Home) { root.goToday(); event.accepted = true } }
        Keys.onEscapePressed: root.dismiss()
        preferredWidth: 336
        preferredHeight: calendarContent.implicitHeight + 2 * Theme.popupInset

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: calendarView
            anchors.fill: parent
            anchors.margins: Theme.popupInset
            contentWidth: width
            contentHeight: calendarContent.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ColumnLayout {
                id: calendarContent
                width: calendarView.width
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "󰃭"
                        color: Theme.glassPanelAccentInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((16) * FontConfig.scale)}

                    Text {
                        Layout.fillWidth: true
                        text: root.monthNames[root.viewDate.getMonth()] + " " + root.viewDate.getFullYear()
                        color: Theme.glassPanelInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((15) * FontConfig.scale)
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: 8
                        color: prevArea.containsMouse ? Theme.chipFill : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "󰅁"
                            color: prevArea.containsMouse ? Theme.accent : Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((15) * FontConfig.scale)}

                        PopupParts.BarPopupAction {
                            label: I18n.t("Предыдущий месяц", "Previous month")
                            id: prevArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onTriggered: root.prevMonth()
                        }
                    }

                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: 8
                        color: nextArea.containsMouse ? Theme.chipFill : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "󰅂"
                            color: nextArea.containsMouse ? Theme.accent : Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((15) * FontConfig.scale)}

                        PopupParts.BarPopupAction {
                            label: I18n.t("Следующий месяц", "Next month")
                            id: nextArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onTriggered: root.nextMonth()
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.todayLabel()
                    color: Theme.glassPanelMutedInk
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((11) * FontConfig.scale)
                    elide: Text.ElideRight
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 7
                    uniformCellWidths: true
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
                    columns: 7
                    uniformCellWidths: true
                    columnSpacing: 2
                    rowSpacing: 2

                    Repeater {
                        model: root.firstWeekday(root.viewDate.getFullYear(), root.viewDate.getMonth())

                        delegate: Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(32 * Theme.popupWidthScale)
                        }
                    }

                    Repeater {
                        model: root.daysInMonth(root.viewDate.getFullYear(), root.viewDate.getMonth())

                        delegate: Rectangle {
                            required property int index
                            property int dayNum: index + 1
                            property bool isCurrentDay: root.isToday(dayNum)

                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(32 * Theme.popupWidthScale)
                            radius: 8
                            color: isCurrentDay ? Theme.emphasis(true, false, false) : "transparent"

                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                            Text {
                                anchors.centerIn: parent
                                text: parent.dayNum
                                color: parent.isCurrentDay ? Theme.accentInk : Theme.fg
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((13) * FontConfig.scale)
                                font.bold: parent.isCurrentDay
                            }

                        }
                    }
                    // Six stable weeks: navigating February to August must not move
                    // the later controls away from the pointer.
                    Repeater {
                        model: 42 - root.firstWeekday(root.viewDate.getFullYear(), root.viewDate.getMonth())
                                  - root.daysInMonth(root.viewDate.getFullYear(), root.viewDate.getMonth())
                        delegate: Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.round(32 * Theme.popupWidthScale)
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(36 * Theme.popupWidthScale)
                    radius: 10
                    color: Theme.chipFill

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            text: root.weatherIcon(root.weatherModule ? root.weatherModule.condition : "")
                            color: Theme.glassPanelAccentInk
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((15) * FontConfig.scale)}

                        Text {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            textFormat: Text.PlainText
                            text: root.weatherLabel()
                            color: root.weatherReady() ? Theme.fg : Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((12) * FontConfig.scale)
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: root.weatherModule !== null && root.weatherModule.loading
                            text: "󰑓"
                            color: Theme.glassPanelMutedInk
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((13) * FontConfig.scale)}
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 120
                    Layout.preferredHeight: Math.round(32 * Theme.popupWidthScale)
                    radius: 8
                    color: todayArea.containsMouse ? Theme.hoverButton() : Theme.chipFill
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("Сегодня", "Today")
                        color: todayArea.containsMouse ? Theme.accentInk : Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((12) * FontConfig.scale)}

                    PopupParts.BarPopupAction {
                        label: I18n.t("Сегодня", "Today")
                        id: todayArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onTriggered: root.goToday()
                    }
                }
            }
        }
    }
}
