import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageNotif
    property var cc: null

    function isFocused(idx) {
        return cc && cc.navZone === "content" && cc.currentPage === "notifications"
            && cc.contentFocusIndex === idx
    }

    function ensureFocusVisible() {
        if (!pageNotif.cc || pageNotif.cc.currentPage !== "notifications" || pageNotif.cc.navZone !== "content") return
        var idx = pageNotif.cc.contentFocusIndex
        if (idx < 5) {
            pageNotif.contentY = 0
            return
        }
        var target = idx - 5
        for (var i = 0; i < itemsRepeater.count; i++) {
            var item = itemsRepeater.itemAt(i)
            if (item && item.flatIndex === target) {
                var top = pageNotif.contentItem.mapFromItem(item, 0, 0).y
                var bottom = top + item.height
                if (top < pageNotif.contentY + 4) pageNotif.contentY = Math.max(0, top - 4)
                else if (bottom > pageNotif.contentY + pageNotif.height - 4)
                    pageNotif.contentY = bottom - pageNotif.height + 4
                return
            }
        }
    }

    Connections {
        target: pageNotif.cc
        function onContentFocusIndexChanged() { pageNotif.ensureFocusVisible() }
        function onNavZoneChanged() { pageNotif.ensureFocusVisible() }
        function onCurrentPageChanged() { pageNotif.ensureFocusVisible() }
    }

    anchors.fill: parent
    opacity: cc && cc.currentPage === "notifications" ? 1 : 0
    visible: opacity > 0
    transform: Translate {
        y: pageNotif.cc && pageNotif.cc.currentPage === "notifications" ? 0 : 10
        Behavior on y { NumberAnimation { duration: Theme.motionEnter; easing.type: Easing.OutCubic } }
    }
    Behavior on opacity { NumberAnimation { duration: Theme.motionDuration(cc && cc.currentPage === "notifications" ? 200 : 120); easing.type: Easing.OutCubic } }
    clip: true
    contentWidth: width
    contentHeight: notifCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: notifCol
        width: parent.width
        spacing: 10

        CCTileGrid {
            id: tilesGrid
            width: parent.width
            minTileWidth: 128
            tileHeight: 68
            maxColumns: 4
            model: [
                { idx: 0, kind: "dnd" },
                { idx: 1, kind: "clear" },
                { idx: 2, kind: "schedule" },
                { idx: 3, kind: "urgent" }
            ]
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                Layout.preferredWidth: tilesGrid.tileWidth
                Layout.preferredHeight: tilesGrid.tileHeight
                width: tilesGrid.tileWidth
                height: tilesGrid.tileHeight
                keyboardFocused: pageNotif.isFocused(modelData.idx)
                iconPixelSize: 20
                icon: {
                    if (modelData.kind === "dnd") return NotificationService.dnd ? "󰂛" : "󰂚"
                    if (modelData.kind === "clear") return "󰆴"
                    if (modelData.kind === "schedule") return "󰅐"
                    return "󰂚"
                }
                text: {
                    if (modelData.kind === "dnd") return NotificationService.dnd ? I18n.t("DND включён", "DND on") : I18n.t("DND выключен", "DND off")
                    if (modelData.kind === "clear") return I18n.t("Очистить всё", "Clear all")
                    if (modelData.kind === "schedule") return NotificationService.scheduleEnabled ? I18n.t("Расписание: вкл", "Schedule on") : I18n.t("Расписание: выкл", "Schedule off")
                    return NotificationService.allowUrgent ? I18n.t("Срочные: вкл", "Urgent on") : I18n.t("Срочные: выкл", "Urgent off")
                }
                subtext: {
                    if (modelData.kind === "dnd") {
                        if (NotificationService.scheduleActive) return I18n.t("По расписанию", "Scheduled")
                        if (NotificationService.manualDnd) return I18n.t("Вручную", "Manual")
                        return I18n.t("Включить вручную", "Enable manually")
                    }
                    if (modelData.kind === "clear") {
                        var n = NotificationService.history ? NotificationService.history.length : 0
                        return n > 0 ? I18n.t("Уведомлений: ", "Notifications: ") + n : I18n.t("История пуста", "History is empty")
                    }
                    if (modelData.kind === "schedule")
                        return NotificationService.scheduleStart + "–" + NotificationService.scheduleEnd
                    return I18n.t("Пропускать при DND", "Allow during DND")
                }
                active: {
                    if (modelData.kind === "dnd") return NotificationService.dnd
                    if (modelData.kind === "schedule") return NotificationService.scheduleEnabled
                    if (modelData.kind === "urgent") return NotificationService.allowUrgent
                    return false
                }
                onClicked: {
                    if (modelData.kind === "dnd") NotificationService.toggleDnd()
                    else if (modelData.kind === "clear") NotificationService.dismissAll()
                    else if (modelData.kind === "schedule") NotificationService.setScheduleEnabled(!NotificationService.scheduleEnabled)
                    else if (modelData.kind === "urgent") NotificationService.setAllowUrgent(!NotificationService.allowUrgent)
                }
            }
        }

        Rectangle {
            id: scheduleRow
            width: parent.width
            height: 44
            radius: 12
            color: scheduleMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
            border.color: pageNotif.isFocused(4) ? Theme.accent : Theme.chipFillHover
            border.width: pageNotif.isFocused(4) ? 2 : 1
            Behavior on color { ColorAnimation { duration: Theme.motionDuration(140) } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionDuration(140) } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    text: "󰅐"
                    color: Theme.accent
                    font.family: FontConfig.family; font.pixelSize: Math.round((15) * FontConfig.scale)}
                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Расписание DND: ", "DND schedule: ") + NotificationService.scheduleStart + "–" + NotificationService.scheduleEnd
                          + (NotificationService.scheduleActive ? I18n.t(" · действует сейчас", " · active now") : "")
                    color: Theme.fg
                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                    elide: Text.ElideRight
                }
                Text {
                    text: I18n.t("Изменить", "Edit")
                    color: Theme.accent
                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); font.bold: true
                }
            }

            MouseArea {
                id: scheduleMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (pageNotif.cc) pageNotif.cc.openNotifScheduleDialog()
            }
        }

        Text {
            visible: NotificationService.history && NotificationService.history.length > 0
            text: I18n.t("История уведомлений", "Notification history")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((12) * FontConfig.scale)
            font.bold: true
        }

        Rectangle {
            visible: !(NotificationService.history && NotificationService.history.length > 0)
            width: parent.width
            height: 72
            radius: 12
            color: Theme.chipFill
            border.color: Theme.chipFillHover
            border.width: 1

            StatusMessage {
                anchors.centerIn: parent
                compact: true
                icon: "󰂜"
                title: I18n.t("Нет уведомлений", "No notifications")
            }
        }

        Repeater {
            id: itemsRepeater
            model: NotificationService.displayItems

            delegate: Item {
                id: rowWrap
                required property var modelData
                required property int index
                readonly property var notification: modelData.kind === "item" ? modelData.item : ({})
                property int flatIndex: modelData.kind === "item" ? modelData.flatIndex : -1

                width: notifCol.width
                height: modelData.kind === "header"
                        ? (groupHeader.visible ? groupHeader.height : 0)
                        : (card.visible ? card.implicitHeight : 0)

                Rectangle {
                    id: groupHeader
                    visible: modelData.kind === "header"
                    width: parent.width
                    height: 24
                    color: "transparent"

                    RowLayout {
                        anchors.fill: parent
                        spacing: 6
                        Text {
                            text: "󰂚"
                            color: Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale)}
                        Text {
                            Layout.fillWidth: true
                            text: modelData.kind === "header" ? (modelData.appName || I18n.t("Приложение", "Application")) : ""
                            color: Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); font.bold: true
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            visible: modelData.kind === "header" && modelData.items > 1
                            width: grpCountText.implicitWidth + 10
                            height: 18
                            radius: 9
                            color: Theme.chipFillHover
                            Text {
                                id: grpCountText
                                anchors.centerIn: parent
                                text: modelData.kind === "header" ? (modelData.items || 0) : 0
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        }
                        Text {
                            text: I18n.t("Очистить", "Clear")
                            color: groupClearMouse.containsMouse ? Theme.red : Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                            MouseArea {
                                id: groupClearMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (modelData.kind === "header") NotificationService.dismissApp(modelData.appName)
                            }
                        }
                    }
                }

                Rectangle {
                    id: card
                    visible: modelData.kind === "item"
                    width: parent.width
                    implicitHeight: cardCol.implicitHeight + 20
                    radius: 10
                    color: Theme.chipFill
                    property bool kbdFocused: pageNotif.isFocused(5 + rowWrap.flatIndex)
                    border.color: kbdFocused ? Theme.accent : (rowWrap.notification.urgency === 2 ? Theme.red : "transparent")
                    border.width: kbdFocused ? 2 : (rowWrap.notification.urgency === 2 ? 1 : 0)

                    Column {
                        id: cardCol
                        x: 10
                        y: 10
                        width: parent.width - 20
                        spacing: 5

                        RowLayout {
                            width: parent.width
                            spacing: 6
                            Text {
                                visible: rowWrap.notification.urgency === 2
                                text: I18n.t("Срочно", "Urgent")
                                color: Theme.red
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale); font.bold: true
                            }
                            Text {
                                text: rowWrap.notification.timestamp
                                      ? Qt.formatDateTime(rowWrap.notification.timestamp, "HH:mm") : ""
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                            Item { Layout.fillWidth: true; height: 1 }
                            Text {
                                text: "󰅖"
                                color: nCloseMouse.containsMouse ? Theme.red : Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                MouseArea {
                                    id: nCloseMouse
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NotificationService.dismiss(rowWrap.notification.id)
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            visible: (rowWrap.notification.summary || "") !== ""
                            text: rowWrap.notification.summary || ""
                            color: Theme.fg
                            font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            visible: (rowWrap.notification.body || "") !== ""
                            text: rowWrap.notification.body || ""
                            color: Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                            wrapMode: Text.WordWrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                        }

                        Item {
                            id: actionWrap
                            width: parent.width
                            readonly property var actions: rowWrap.notification.actions || []
                            readonly property int rows: Math.ceil(actionWrap.actions.length / actionTiles.cols)
                            height: rows * 32 + Math.max(0, rows - 1) * 10
                            visible: actionWrap.actions.length > 0

                            GridLayout {
                                id: actionTiles
                                anchors.top: parent.top
                                width: parent.width
                                readonly property int tileW: 84
                                readonly property int tileH: 32
                                readonly property int gap: 10
                                readonly property int cols: Math.max(1, Math.min(actionWrap.actions.length, Math.floor((width + gap) / (tileW + gap))))
                                columns: cols
                                columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                                rowSpacing: gap

                                Repeater {
                                    model: actionWrap.actions
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: 84
                                        height: 32
                                        radius: 14
                                        color: aMouse.containsMouse ? Theme.emphasis(false, false, aMouse.containsMouse) : Theme.chipFillHover
                                        border.color: Theme.chipFillHover; border.width: 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionDuration(140) } }
                                        Text {
                                            anchors.centerIn: parent
                                            width: 72
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData.text || modelData.identifier || I18n.t("Действие", "Action")
                                            color: aMouse.containsMouse ? Theme.accentInk : Theme.fg
                                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                        MouseArea {
                                            id: aMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: NotificationService.invokeAction(rowWrap.notification.id, modelData.identifier)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
