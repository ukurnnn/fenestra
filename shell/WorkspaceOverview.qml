pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import "WorkspaceOverviewModel.js" as OverviewModel

PanelWindow {
    id: root
    visible: false
    color: "transparent"
    exclusiveZone: 0
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Component.onCompleted: root.WlrLayershell.namespace = "quickshell-workspace-overview"

    readonly property var spaces: root.visible ? OverviewModel.workspacesFor(NiriService.allWorkspaces) : []
    readonly property var matches: root.visible
        ? OverviewModel.windowsFor(NiriService.windows, root.workspaceId, query.text) : []
    readonly property var moveTargets: root.moveId === null ? []
        : root.spaces.filter(space => {
            const window = OverviewModel.lookup(NiriService.windows, root.moveId)
            return window && window.workspace_id !== space.id
        })

    property var workspaceId: null
    property var moveId: null
    property int row: 0
    property string errorMessage: ""
    property bool closeAfterRequest: false
    property bool pendingAction: false
    property var selectedTarget: null

    function workspaceLabel(space: var): string {
        if (!space)
            return I18n.t("Неизвестное пространство", "Unknown workspace")
        const base = space.name || I18n.t("Пространство ", "Workspace ") + space.idx
        return base + (space.output ? " · " + space.output : "")
    }

    function windowLabel(win: var): string {
        return win ? (win.title || win.app_id || I18n.t("Без названия", "Untitled window")) : ""
    }

    function refreshRow(): void {
        const count = root.moveId === null ? root.matches.length : root.moveTargets.length
        root.row = Math.max(0, Math.min(root.row, count - 1))
        if (count) choices.positionViewAtIndex(root.row, ListView.Contain)
    }

    function changeRow(delta: int): void {
        root.row += delta
        root.refreshRow()
        if (root.moveId !== null) {
            const target = root.moveTargets[root.row]
            root.selectedTarget = target ? target.id : null
        }
    }

    function dispatch(payload: var, closeAfter: bool): void {
        if (root.pendingAction)
            return
        if (!payload || !action.path) {
            root.errorMessage = I18n.t("Элемент больше недоступен", "This item is no longer available")
            return
        }
        root.errorMessage = ""
        root.closeAfterRequest = closeAfter
        action.payload = JSON.stringify(payload) + "\n"
        root.pendingAction = true
        replyTimeout.restart()
        action.connected = true
    }

    function finishAction(success: bool): void {
        if (!root.pendingAction)
            return
        root.pendingAction = false
        replyTimeout.stop()
        action.connected = false
        if (!root.visible)
            return
        if (!success) {
            root.errorMessage = I18n.t("Niri не выполнил действие", "Niri did not accept the action")
        } else if (root.closeAfterRequest) {
            root.visible = false
        } else {
            root.cancelMove()
        }
    }

    function activate(index: int): void {
        if (root.moveId !== null) {
            root.dispatch(OverviewModel.moveWindow(NiriService.windows,
                NiriService.allWorkspaces, root.moveId, root.selectedTarget), false)
            return
        }
        const win = root.matches[index]
        if (win) {
            root.dispatch(OverviewModel.focusWindow(NiriService.windows, win.id), true)
        } else if (root.workspaceId !== null && query.text.trim() === "") {
            root.dispatch(OverviewModel.focusWorkspace(NiriService.allWorkspaces, root.workspaceId), true)
        }
    }

    function selectSpace(id: var): void {
        root.workspaceId = id
        root.row = 0
        query.forceActiveFocus()
    }

    function nextSpace(): void {
        const ids = [null].concat(root.spaces.map(space => space.id))
        const next = (ids.indexOf(root.workspaceId) + 1) % ids.length
        root.selectSpace(ids[next])
    }

    function beginMove(): void {
        const win = root.matches[root.row]
        if (!win || !root.spaces.some(space => space.id !== win.workspace_id))
            return
        root.moveId = win.id
        root.row = 0
        const destination = root.moveTargets[0]
        root.selectedTarget = destination ? destination.id : null
        choices.forceActiveFocus()
    }

    function cancelMove(): void {
        root.moveId = null
        root.selectedTarget = null
        root.row = 0
        query.forceActiveFocus()
    }

    function dismiss(): void {
        if (root.moveId !== null) root.cancelMove()
        else root.visible = false
    }

    onVisibleChanged: {
        if (root.visible) {
            root.workspaceId = null
            root.moveId = null
            root.row = 0
            root.errorMessage = ""
            query.clear()
            query.forceActiveFocus()
        } else {
            root.moveId = null
            root.closeAfterRequest = false
        }
    }
    onMatchesChanged: if (root.visible && root.moveId === null) root.refreshRow()
    onSpacesChanged: {
        if (root.workspaceId !== null && !OverviewModel.lookup(root.spaces, root.workspaceId))
            root.selectSpace(null)
    }
    onMoveTargetsChanged: {
        if (!root.visible || root.moveId === null)
            return
        const index = root.moveTargets.findIndex(space => space.id === root.selectedTarget)
        if (index >= 0) {
            root.row = index
            root.refreshRow()
        } else if (root.selectedTarget !== null) {
            // Do not silently substitute a different destination after a workspace disappears.
            root.selectedTarget = null
            root.row = -1
        }
    }

    // The Niri JSON socket is available even on versions without the raw-request CLI.
    Socket {
        id: action
        property string payload: ""
        path: Quickshell.env("NIRI_SOCKET") || ""
        onConnectedChanged: {
            if (action.connected && root.pendingAction) {
                action.write(action.payload)
                action.flush()
            }
        }
        onError: _error => root.finishAction(false)
        parser: SplitParser {
            onRead: line => {
                try { root.finishAction(JSON.parse(line).Ok === "Handled") }
                catch (_error) { root.finishAction(false) }
            }
        }
    }

    Timer {
        id: replyTimeout
        interval: 2000
        onTriggered: root.finishAction(false)
    }

    Item {
        anchors.fill: parent

        MouseArea {
            anchors.fill: parent
            onClicked: root.visible = false
        }

        Rectangle {
            id: panel
            anchors.centerIn: parent
            width: Math.min(parent.width - 24, 880)
            height: Math.min(parent.height - 24, 620)
            radius: Theme.materialActive ? 28 : 18
            color: Theme.bg
            border.width: 1
            border.color: Theme.glassBorder
            clip: true

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: I18n.t("Рабочие пространства", "Workspace overview")
                        color: Theme.fg
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(21 * FontConfig.scale)
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Button {
                        text: I18n.t("Закрыть", "Close")
                        onClicked: root.visible = false
                    }
                }

                TextField {
                    id: query
                    Layout.fillWidth: true
                    visible: root.moveId === null
                    placeholderText: I18n.t("Поиск по названию окна или приложения", "Search window titles or apps")
                    color: Theme.fg
                    placeholderTextColor: Theme.fgMuted
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(14 * FontConfig.scale)
                    focus: true
                    onActiveFocusChanged: if (Quickshell.env("FENESTRA_TEST_OVERVIEW_TRACE") === "1")
                        console.log("WorkspaceOverview search focus:", activeFocus, root.visible)
                    selectByMouse: true
                    background: Rectangle {
                        radius: Theme.materialActive ? 20 : 10
                        color: Theme.chipFill
                        border.width: 1
                        border.color: query.activeFocus ? Theme.accent : Theme.glassBorder
                    }
                    onTextChanged: {
                        root.row = 0
                        root.refreshRow()
                    }
                    Keys.onPressed: event => {
                        if (Quickshell.env("FENESTRA_TEST_OVERVIEW_TRACE") === "1")
                            console.log("WorkspaceOverview key:", event.key)
                        if (event.key === Qt.Key_Down) {
                            root.changeRow(1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Up) {
                            root.changeRow(-1)
                            event.accepted = true
                        } else if (event.key === Qt.Key_Escape) {
                            root.dismiss()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            root.activate(root.row)
                            event.accepted = true
                        } else if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_M) {
                            root.beginMove()
                            event.accepted = true
                        } else if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_Tab) {
                            root.nextSpace()
                            event.accepted = true
                        }
                    }
                }

                Label {
                    visible: root.moveId !== null
                    Layout.fillWidth: true
                    text: I18n.t("Куда переместить: ", "Move to workspace: ")
                        + root.windowLabel(OverviewModel.lookup(NiriService.windows, root.moveId))
                    textFormat: Text.PlainText
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round(15 * FontConfig.scale)
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    spacing: 12

                    ListView {
                        id: workspaceRail
                        visible: root.moveId === null
                        Layout.fillHeight: true
                        Layout.preferredWidth: Math.min(panel.width * 0.32, 215 * FontConfig.scale)
                        clip: true
                        spacing: 5
                        model: [null].concat(root.spaces)
                        ScrollBar.vertical: ScrollBar {}
                        delegate: Rectangle {
                            id: spaceRow
                            required property var modelData
                            width: workspaceRail.width - 7
                            height: Math.round(40 * FontConfig.scale)
                            radius: Theme.materialActive ? 18 : 8
                            color: (spaceRow.modelData ? spaceRow.modelData.id : null) === root.workspaceId
                                ? Theme.chipFillHover : Theme.chipFill
                            border.width: 1
                            border.color: (spaceRow.modelData ? spaceRow.modelData.id : null) === root.workspaceId
                                ? Theme.accent : Theme.glassBorder
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: Text.AlignVCenter
                                textFormat: Text.PlainText
                                text: spaceRow.modelData
                                    ? (spaceRow.modelData.is_focused ? "• " : "") + root.workspaceLabel(spaceRow.modelData)
                                    : I18n.t("Все окна", "All windows")
                                elide: Text.ElideRight
                                color: Theme.fg
                                font.family: FontConfig.family
                                font.pixelSize: Math.round(13 * FontConfig.scale)
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.selectSpace(spaceRow.modelData ? spaceRow.modelData.id : null)
                            }
                        }
                    }

                    ListView {
                        id: choices
                        Layout.fillHeight: true
                        Layout.fillWidth: true
                        clip: true
                        spacing: 5
                        currentIndex: root.row
                        keyNavigationEnabled: false
                        model: root.moveId === null ? root.matches : root.moveTargets
                        ScrollBar.vertical: ScrollBar {}
                        Keys.onDownPressed: root.changeRow(1)
                        Keys.onUpPressed: root.changeRow(-1)
                        Keys.onEscapePressed: root.dismiss()
                        Keys.onReturnPressed: root.activate(root.row)
                        Keys.onEnterPressed: root.activate(root.row)

                        delegate: Rectangle {
                            id: choiceRow
                            required property var modelData
                            required property int index
                            width: choices.width - 7
                            height: Math.round((root.moveId === null ? 54 : 42) * FontConfig.scale)
                            radius: Theme.materialActive ? 18 : 8
                            color: choiceRow.index === root.row ? Theme.chipFillHover : Theme.chipFill
                            border.width: 1
                            border.color: choiceRow.index === root.row ? Theme.accent : Theme.glassBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 10

                                IconImage {
                                    visible: root.moveId === null
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    readonly property string desktopId: String(choiceRow.modelData.app_id || "")
                                    source: Quickshell.iconPath(/^[A-Za-z0-9._-]+$/.test(desktopId) && desktopId !== "." && desktopId !== ".."
                                        ? desktopId : "application-x-executable", "application-x-executable")
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: root.moveId === null
                                            ? root.windowLabel(choiceRow.modelData) : root.workspaceLabel(choiceRow.modelData)
                                        color: Theme.fg
                                        elide: Text.ElideRight
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round(14 * FontConfig.scale)
                                    }
                                    Text {
                                        visible: root.moveId === null
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: root.workspaceLabel(OverviewModel.lookup(root.spaces, choiceRow.modelData.workspace_id))
                                        color: Theme.fgMuted
                                        elide: Text.ElideRight
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round(11 * FontConfig.scale)
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    root.row = choiceRow.index
                                    if (root.moveId !== null) root.selectedTarget = choiceRow.modelData.id
                                }
                                onDoubleClicked: if (root.moveId === null) root.activate(choiceRow.index)
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            width: Math.max(0, choices.width - 24)
                            visible: choices.count === 0
                            text: root.moveId !== null ? I18n.t("Нет доступного назначения", "No destination available")
                                : root.spaces.length === 0 ? I18n.t("Нет данных от Niri", "No workspace data from Niri")
                                : I18n.t("Окна не найдены", "No matching windows")
                            color: Theme.fgMuted
                            font.family: FontConfig.family
                            font.pixelSize: Math.round(13 * FontConfig.scale)
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                        }
                    }
                }

                Label {
                    Layout.fillWidth: true
                    visible: root.errorMessage !== ""
                    text: root.errorMessage
                    color: Theme.fg
                    wrapMode: Text.Wrap
                }

                RowLayout {
                    Layout.fillWidth: true

                    Label {
                        Layout.fillWidth: true
                        text: root.moveId === null ? I18n.t("↑↓ Окна · Ctrl+Tab Пространство · Esc", "↑↓ Windows · Ctrl+Tab Workspace · Esc")
                            : I18n.t("↑↓ Назначение · Enter Переместить · Esc Отмена", "↑↓ Destination · Enter Move · Esc Cancel")
                        color: Theme.fgMuted
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(11 * FontConfig.scale)
                        elide: Text.ElideRight
                    }
                    Button {
                        visible: root.moveId === null && root.matches.length > 0
                        enabled: !root.pendingAction
                        text: I18n.t("Открыть окно", "Focus window")
                        onClicked: root.activate(root.row)
                    }
                    Button {
                        visible: root.workspaceId !== null && root.moveId === null
                        enabled: !root.pendingAction
                        text: I18n.t("Открыть пространство", "Focus workspace")
                        onClicked: root.dispatch(OverviewModel.focusWorkspace(NiriService.allWorkspaces, root.workspaceId), true)
                    }
                    Button {
                        visible: root.moveId !== null
                        text: I18n.t("Отмена", "Cancel")
                        onClicked: root.cancelMove()
                    }
                    Button {
                        enabled: !root.pendingAction && (root.moveId === null
                            ? root.matches.length > 0 && root.spaces.length > 1 : root.selectedTarget !== null)
                        text: root.moveId === null ? I18n.t("Переместить…", "Move…") : I18n.t("Переместить", "Move")
                        onClicked: if (root.moveId === null) root.beginMove(); else root.activate(root.row)
                    }
                }
            }
        }
    }
}
