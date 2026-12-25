pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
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

    readonly property var spaces: root.visible ? OverviewModel.workspacesFor(CompositorService.allWorkspaces) : []
    readonly property var matches: root.visible
        ? OverviewModel.windowsFor(CompositorService.windows, root.workspaceId, query.text) : []
    readonly property var moveTargets: root.moveId === null ? []
        : root.spaces.filter(space => {
            const window = OverviewModel.lookup(CompositorService.windows, root.moveId)
            return window && window.workspace_id !== space.id
        })

    property var workspaceId: null
    property var moveId: null
    property int row: 0
    property string errorMessage: ""
    property int viewRevision: 0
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
        if (!payload || !CompositorService.streamConnected) {
            root.errorMessage = I18n.t("Элемент больше недоступен", "This item is no longer available")
            return
        }
        root.errorMessage = ""
        root.pendingAction = true
        const revision = root.viewRevision
        CompositorService.requestAction(payload, success => {
            // The overlay may have closed and reopened while the compositor replied.
            if (!root || !root.visible || root.viewRevision !== revision) return
            root.pendingAction = false
            if (!success) {
                root.errorMessage = I18n.t("Композитор не выполнил действие", "The compositor did not accept the action")
            } else if (closeAfter) {
                root.visible = false
            } else {
                root.cancelMove()
            }
        })
    }

    function activate(index: int): void {
        if (root.moveId !== null) {
            root.dispatch(OverviewModel.moveWindow(CompositorService.windows,
                CompositorService.allWorkspaces, root.moveId, root.selectedTarget), false)
            return
        }
        const win = root.matches[index]
        if (win) {
            root.dispatch(OverviewModel.focusWindow(CompositorService.windows, win.id), true)
        } else if (root.workspaceId !== null && query.text.trim() === "") {
            root.dispatch(OverviewModel.focusWorkspace(CompositorService.allWorkspaces, root.workspaceId), true)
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
        root.viewRevision++
        root.pendingAction = false
        if (root.visible) {
            root.workspaceId = null
            root.moveId = null
            root.row = 0
            root.errorMessage = ""
            query.clear()
            query.forceActiveFocus()
        } else {
            root.moveId = null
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

    // Qt's default Button visuals otherwise ignore the selected shell style.
    // Keep Control keyboard semantics, while painting Fenestra roles.
    component OverviewButton: Button {
        id: action
        property bool primary: false
        font.family: FontConfig.family
        font.pixelSize: Math.round(12 * FontConfig.scale)
        leftPadding: Math.round(14 * FontConfig.scale)
        rightPadding: leftPadding
        topPadding: Math.round(8 * FontConfig.scale)
        bottomPadding: topPadding
        opacity: enabled ? 1 : Theme.disabledOpacity
        contentItem: Text {
            text: action.text
            color: action.primary ? Theme.tileSelectedInk
                : Theme.tileInk(false, action.hovered || action.down, false, action.background.color)
            font: action.font
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            implicitHeight: Math.round(36 * FontConfig.scale)
            radius: Theme.materialActive ? height / 2 : Theme.tileRadius
            color: action.primary ? Theme.tileSelectedFill : Theme.tileFill(false, action.hovered || action.down)
            border.width: action.visualFocus ? Theme.focusWidth : 1
            border.color: action.visualFocus
                ? Theme.controlFocusInk(color, action.primary ? Theme.tileSelectedInk : Theme.fg)
                : action.primary ? "transparent" : Theme.glassBorder
        }
    }

    PopupReveal { id: reveal; shown: root.visible }
    NativePanelBackdrop {
        id: nativeBackdrop
        host: root
        target: panel
        cornerRadius: panel.radius
        presenting: reveal.progress > 0
    }
    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !nativeBackdrop.layerRequested && reveal.progress > 0 ? panel : null; radius: Theme.popupRadius }
    }

    Item {
        anchors.fill: parent
        // The footer and Close button can also own focus after keyboard traversal.
        // Escape must work there just as it does from search and the results list.
        Keys.onEscapePressed: event => { root.dismiss(); event.accepted = true }

        MouseArea {
            anchors.fill: parent
            onClicked: root.visible = false
        }

        GlassSurface {
            id: panel
            anchors.centerIn: parent
            width: Math.min(parent.width - 24, 880)
            height: Math.min(parent.height - 24, 620)
            radius: Theme.materialActive ? 28 : Theme.popupRadius
            opacity: nativeBackdrop.engaged ? 1 : reveal.progress
            contentOpacity: nativeBackdrop.engaged ? reveal.progress : 1
            scale: nativeBackdrop.requested ? 1 : 1 - (1 - reveal.progress) * (Theme.materialActive ? 0.045 : 0.015)
            transform: Translate { y: nativeBackdrop.requested ? (1 - reveal.spatialProgress) * 10 * Theme.motionIntensity : 0 }
            base: Theme.glassPanel
            edge: Theme.glassBorderStrong
            borderWidth: 1
            readingSurface: true
            materialKind: "panel"
            compositorGlass: nativeBackdrop.engaged
            clip: true

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Math.min(20, Math.max(8, panel.width * 0.025))
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: I18n.t("Рабочие пространства", "Workspace overview")
                        color: Theme.glassPanelInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(21 * FontConfig.scale)
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    OverviewButton {
                        text: I18n.t("Закрыть", "Close")
                        onClicked: root.visible = false
                    }
                }

                TextField {
                    id: query
                    Layout.fillWidth: true
                    visible: root.moveId === null
                    placeholderText: I18n.t("Поиск по названию окна или приложения", "Search window titles or apps")
                    color: Theme.glassPanelInk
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
                        + root.windowLabel(OverviewModel.lookup(CompositorService.windows, root.moveId))
                    textFormat: Text.PlainText
                    color: Theme.glassPanelInk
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
                            readonly property bool selected: (spaceRow.modelData ? spaceRow.modelData.id : null) === root.workspaceId
                            color: selected ? Theme.tileSelectedFill : Theme.tileFill(false, spacePointer.containsMouse)
                            border.width: 1
                            border.color: Theme.glassBorder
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
                                color: Theme.tileInk(spaceRow.selected, spacePointer.containsMouse, false, spaceRow.color)
                                font.family: FontConfig.family
                                font.pixelSize: Math.round(13 * FontConfig.scale)
                            }
                            MouseArea {
                                id: spacePointer
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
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
                            readonly property bool selected: choiceRow.index === root.row
                            color: selected ? Theme.tileSelectedFill : Theme.tileFill(false, choicePointer.containsMouse)
                            border.width: 1
                            border.color: Theme.glassBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 10

                                Item {
                                    visible: root.moveId === null
                                    Layout.preferredWidth: Math.round(28 * FontConfig.scale)
                                    Layout.preferredHeight: Math.round(28 * FontConfig.scale)
                                    readonly property string desktopId: String(choiceRow.modelData.app_id || "")
                                    IconImage {
                                        id: choiceIcon
                                        anchors.fill: parent
                                        source: /^[A-Za-z0-9._-]+$/.test(parent.desktopId) && parent.desktopId !== "." && parent.desktopId !== ".."
                                            ? Quickshell.iconPath(parent.desktopId, true) : ""
                                        asynchronous: true
                                        visible: String(source) !== "" && status === Image.Ready
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: !choiceIcon.visible
                                        text: root.windowLabel(choiceRow.modelData).charAt(0).toUpperCase()
                                        font.family: FontConfig.family
                                        font.bold: true
                                        font.pixelSize: Math.round(16 * FontConfig.scale)
                                        color: Theme.tileInk(choiceRow.selected, choicePointer.containsMouse, false, choiceRow.color)
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: root.moveId === null
                                            ? root.windowLabel(choiceRow.modelData) : root.workspaceLabel(choiceRow.modelData)
                                        color: Theme.tileInk(choiceRow.selected, choicePointer.containsMouse, false, choiceRow.color)
                                        elide: Text.ElideRight
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round(14 * FontConfig.scale)
                                    }
                                    Text {
                                        visible: root.moveId === null
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: root.workspaceLabel(OverviewModel.lookup(root.spaces, choiceRow.modelData.workspace_id))
                                        color: Theme.tileInk(choiceRow.selected, choicePointer.containsMouse, true, choiceRow.color)
                                        elide: Text.ElideRight
                                        font.family: FontConfig.family
                                        font.pixelSize: Math.round(11 * FontConfig.scale)
                                    }
                                }
                            }
                            MouseArea {
                                id: choicePointer
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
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
                                : root.spaces.length === 0 ? I18n.t("Нет данных о рабочих столах", "No workspace data from the compositor")
                                : I18n.t("Окна не найдены", "No matching windows")
                            color: Theme.glassPanelMutedInk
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
                    color: Theme.glassPanelInk
                    wrapMode: Text.Wrap
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    Label {
                        Layout.fillWidth: true
                        text: root.moveId === null ? I18n.t("↑↓ Окна · Ctrl+Tab Пространство · Esc", "↑↓ Windows · Ctrl+Tab Workspace · Esc")
                            : I18n.t("↑↓ Назначение · Enter Переместить · Esc Отмена", "↑↓ Destination · Enter Move · Esc Cancel")
                        color: Theme.glassPanelMutedInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(11 * FontConfig.scale)
                        elide: Text.ElideRight
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        spacing: 6
                        OverviewButton {
                            primary: true
                            visible: root.moveId === null && root.matches.length > 0
                            enabled: !root.pendingAction
                            text: I18n.t("Открыть окно", "Focus window")
                            onClicked: root.activate(root.row)
                        }
                        OverviewButton {
                            visible: root.workspaceId !== null && root.moveId === null
                            enabled: !root.pendingAction
                            text: I18n.t("Открыть пространство", "Focus workspace")
                            onClicked: root.dispatch(OverviewModel.focusWorkspace(CompositorService.allWorkspaces, root.workspaceId), true)
                        }
                        OverviewButton {
                            visible: root.moveId !== null
                            text: I18n.t("Отмена", "Cancel")
                            onClicked: root.cancelMove()
                        }
                        OverviewButton {
                            primary: root.moveId !== null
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
}
