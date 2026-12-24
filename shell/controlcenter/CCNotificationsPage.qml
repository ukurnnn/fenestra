pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Flickable {
    id: pageNotif
    readonly property bool showingPage: !!cc && cc.visible && cc.currentPage === "notifications"
    onShowingPageChanged: if (!showingPage && focusDialog.item) focusDialog.item.close()
    property var cc: null
    readonly property CCGridNavigation gridNavigation: CCGridNavigation {
        page: pageNotif
        groups: {
            const groups = [tilesGrid, [scheduleRow], [focusRow]]
            // Describe actual rows; resolve delegates only on activation/focus, after creation.
            const entries = NotificationService.displayItems
            for (let i = 0; i < entries.length; i++) {
                const entry = entries[i]
                if (entry.kind === "header") {
                    const count = entry.items > 0 ? 2 : 1
                    groups.push({ count, columns: count, itemAt: j => j === 0 ? itemsRepeater.itemAt(i) : itemsRepeater.itemAt(i)?.clearControl })
                } else {
                    groups.push({ count: 1, itemAt: () => itemsRepeater.itemAt(i) })
                    const n = entry.item.actions.length
                    if (n) groups.push({ count: n, columns: Math.max(1, Math.min(n, Math.floor((pageNotif.width - 10) / 94))),
                                         itemAt: j => itemsRepeater.itemAt(i)?.actionControls.itemAt(j) })
                }
            }
            return groups
        }
    }

    function focusedControl(control) {
        return pageNotif.gridNavigation.focused && pageNotif.gridNavigation.itemAt(pageNotif.cc.contentFocusIndex) === control
    }

    function isFocused(idx) {
        return pageNotif.cc && pageNotif.cc.navZone === "content" && pageNotif.cc.currentPage === "notifications"
            && pageNotif.cc.contentFocusIndex === idx
    }
    anchors.fill: parent
    clip: true
    contentWidth: width
    contentHeight: notifCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    FontMetrics {
        id: tileIconMetrics
        font.family: FontConfig.family
        font.pixelSize: Math.round(20 * FontConfig.scale)
    }
    FontMetrics {
        id: tileTitleMetrics
        font.family: FontConfig.family
        font.pixelSize: Math.round(11 * FontConfig.scale)
    }
    FontMetrics {
        id: tileDetailMetrics
        font.family: FontConfig.family
        font.pixelSize: Math.round(10 * FontConfig.scale)
    }

    Column {
        id: notifCol
        width: parent.width
        spacing: 10

        CCTileGrid {
            id: tilesGrid
            width: parent.width
            minTileWidth: Math.round(128 * FontConfig.scale)
            // CCTile can occupy an icon, two title lines and a detail line.
            // Account for actual active-font metrics and both 4px gaps.
            tileHeight: Math.max(76, Math.ceil(tileIconMetrics.height + 2 * tileTitleMetrics.height
                                               + tileDetailMetrics.height + 8 + 16))
            // A balanced two-column grid at large typography and on narrower
            // windows; no clipped four-up cards or orphan third column.
            maxColumns: FontConfig.scale > 1.2 || width < 4 * minTileWidth + 3 * spacing ? 2 : 4
            model: [
                { idx: 0, kind: "dnd" },
                { idx: 1, kind: "clear" },
                { idx: 2, kind: "schedule" },
                { idx: 3, kind: "urgent" }
            ]
            tileDelegate: CCTile {
                required property var modelData
                required property int index
                objectName: "cc-notif-quick-" + modelData.kind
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
                        if (NotificationService.focusReason)
                            return I18n.t("Авто · ", "Auto · ") + NotificationService.focusReason
                        if (NotificationService.scheduleActive) return I18n.t("По расписанию", "Scheduled")
                        if (NotificationService.manualDnd) return I18n.t("Вручную", "Manual")
                        if (AutomationService.quiet) return I18n.t("По сценарию", "Shell scenario")
                        return I18n.t("Включить вручную", "Enable manually")
                    }
                    if (modelData.kind === "clear") {
                        let n = NotificationService.history ? NotificationService.history.length : 0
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
            function activate() { pageNotif.cc.openNotifScheduleDialog() }
            Accessible.role: Accessible.Button
            Accessible.name: I18n.t("Изменить расписание DND", "Edit DND schedule")
            Accessible.description: NotificationService.scheduleStart + "–" + NotificationService.scheduleEnd
            Accessible.onPressAction: activate()
            width: parent.width
            height: Math.max(44, scheduleBody.implicitHeight + 20)
            radius: 12
            color: scheduleMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
            border.color: pageNotif.isFocused(4) ? Theme.accent : Theme.chipFillHover
            border.width: pageNotif.isFocused(4) ? 2 : 1
            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

            RowLayout {
                id: scheduleBody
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
                    Layout.minimumWidth: 0
                    text: I18n.t("Расписание DND: ", "DND schedule: ") + NotificationService.scheduleStart + "–" + NotificationService.scheduleEnd
                          + (NotificationService.scheduleActive ? I18n.t(" · действует сейчас", " · active now") : "")
                    color: Theme.fg
                    font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                    wrapMode: Text.Wrap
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
                onClicked: scheduleRow.activate()
            }
        }

        CCTile {
            id: focusRow
            width: parent.width
            height: Math.max(52, Math.round(46 * FontConfig.scale))
            keyboardFocused: pageNotif.isFocused(5)
            active: NotificationService.matchingRules.length > 0
            text: I18n.t("Правила фокуса", "Focus rules")
            subtext: I18n.t("Сохранено: ", "Saved: ") + NotificationService.focusRules.length +
                    I18n.t(" · действует сейчас: ", " · active now: ") + NotificationService.matchingRules.length
            onClicked: focusDialog.show()
        }

        Loader {
            id: focusDialog
            active: false
            source: "CCNotificationFocusDialog.qml"
            function show() {
                if (!pageNotif.showingPage) return
                if (item) item.open(); else active = true
            }
            onLoaded: if (pageNotif.showingPage) item.open()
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
                function activate() {
                    if (modelData.kind === "item") NotificationService.dismiss(notification.id)
                    else NotificationService.toggleAppMute(modelData.appName)
                }
                required property var modelData
                required property int index
                readonly property var notification: modelData.kind === "item" ? modelData.item : ({})
                readonly property alias clearControl: groupClear
                readonly property alias actionControls: actionRepeater
                readonly property bool focusedRow: pageNotif.focusedControl(rowWrap)
                readonly property bool muted: modelData.kind === "header" && NotificationService.isMuted(modelData.appName)

                width: notifCol.width
                height: modelData.kind === "header"
                        ? (groupHeader.visible ? groupHeader.height : 0)
                        : (card.visible ? card.implicitHeight : 0)

                Rectangle {
                    id: groupHeader
                    visible: rowWrap.modelData.kind === "header"
                    width: parent.width
                    height: 32
                    color: "transparent"

                    RowLayout {
                        anchors.fill: parent
                        spacing: 6
                        Text {
                            text: rowWrap.muted ? "󰂛" : "󰂚"
                            color: Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale)}
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: rowWrap.modelData.kind === "header" ? (rowWrap.modelData.appName || I18n.t("Приложение", "Application")) : ""
                            color: Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); font.bold: true
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            visible: rowWrap.modelData.kind === "header" && rowWrap.modelData.items > 1
                            implicitWidth: grpCountText.implicitWidth + 10
                            implicitHeight: 18
                            radius: 9
                            color: Theme.chipFillHover
                            Text {
                                id: grpCountText
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                            text: rowWrap.modelData.kind === "header" ? (rowWrap.modelData.items || 0) : 0
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        }
                        Rectangle {
                            Accessible.role: Accessible.Button
                            Accessible.name: muteLabel.text + ": " + (rowWrap.modelData.appName || I18n.appFallback)
                            Accessible.onPressAction: if (visible) rowWrap.activate()
                            implicitWidth: muteLabel.implicitWidth + 18
                            implicitHeight: 28
                            radius: 10
                            color: muteMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                            border.color: rowWrap.focusedRow ? Theme.accent : "transparent"
                            border.width: 2
                            Text {
                                id: muteLabel
                                anchors.centerIn: parent
                                text: rowWrap.muted ? I18n.t("Включить баннеры", "Unmute popups")
                                                    : I18n.t("Скрыть баннеры", "Mute popups")
                                color: rowWrap.muted ? Theme.accent : Theme.fg
                                font.family: FontConfig.family
                                font.pixelSize: Math.round(11 * FontConfig.scale)
                            }
                            MouseArea {
                                id: muteMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: rowWrap.activate()
                            }
                        }
                        Text {
                            id: groupClear
                            function activate() { NotificationService.dismissApp(rowWrap.modelData.appName) }
                            Accessible.role: Accessible.Button
                            Accessible.name: I18n.t("Очистить уведомления: ", "Clear notifications: ") + (rowWrap.modelData.appName || I18n.appFallback)
                            Accessible.onPressAction: if (visible) activate()
                            font.underline: pageNotif.focusedControl(groupClear)
                            visible: rowWrap.modelData.kind === "header" && rowWrap.modelData.items > 0
                            text: I18n.t("Очистить", "Clear")
                            color: groupClearMouse.containsMouse ? Theme.red : Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                            MouseArea {
                                id: groupClearMouse
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: groupClear.activate()
                            }
                        }
                    }
                }

                Rectangle {
                    id: card
                    visible: rowWrap.modelData.kind === "item"
                    width: parent.width
                    implicitHeight: cardCol.implicitHeight + 20
                    radius: 10
                    color: Theme.chipFill
                    property bool kbdFocused: rowWrap.focusedRow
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
                            Item { Layout.fillWidth: true; implicitHeight: 1 }
                            Text {
                                text: "󰅖"
                                Accessible.role: Accessible.Button
                                Accessible.name: I18n.t("Закрыть уведомление", "Dismiss notification")
                                Accessible.description: rowWrap.notification.summary || ""
                                Accessible.onPressAction: if (visible) rowWrap.activate()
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
                            textFormat: Text.PlainText
                            text: rowWrap.notification.summary || ""
                            color: Theme.fg
                            font.family: FontConfig.family; font.pixelSize: Math.round((13) * FontConfig.scale); font.bold: true
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            visible: (rowWrap.notification.body || "") !== ""
                            textFormat: Text.PlainText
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
                                    id: actionRepeater
                                    model: actionWrap.actions
                                    delegate: Rectangle {
                                        id: actionButton
                                        required property var modelData
                                        function activate() { NotificationService.invokeAction(rowWrap.notification.id, modelData.identifier) }
                                        Accessible.role: Accessible.Button
                                        Accessible.name: modelData.text
                                        Accessible.onPressAction: activate()
                                        width: 84
                                        height: 32
                                        radius: 14
                                        color: aMouse.containsMouse ? Theme.emphasis(false, false, aMouse.containsMouse) : Theme.chipFillHover
                                        border.color: pageNotif.focusedControl(actionButton) ? Theme.accent : Theme.chipFillHover; border.width: pageNotif.focusedControl(actionButton) ? 2 : 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                        Text {
                                            anchors.centerIn: parent
                                            width: 72
                                            horizontalAlignment: Text.AlignHCenter
                                            textFormat: Text.PlainText
                                            text: actionButton.modelData.text || actionButton.modelData.identifier || I18n.t("Действие", "Action")
                                            color: aMouse.containsMouse ? Theme.accentInk : Theme.fg
                                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                        MouseArea {
                                            id: aMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: actionButton.activate()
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
