pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: root
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    visible: false
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-clipboard"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? clipboardBox : null; radius: clipboardBox.radius }
    }

    property var items: []
    property string searchText: ""
    property var filteredItems: []

    IpcHandler {
        target: "clipboard"
        function toggle(): void { root.visible = !root.visible }
    }

    function loadItems() {
        listProc.running = true
    }

    function filterItems(query) {
        if (!query || query.length === 0) {
            filteredItems = items
            return
        }
        var q = query.toLowerCase()
        filteredItems = items.filter(function(item) {
            return item.text.toLowerCase().includes(q)
        })
    }

    function copyItem(id) {
        copyProc.command = ["bash", "-c", "setsid -f nohup sh -c 'cliphist decode " + id + " | wl-copy' >/dev/null 2>&1"]
        copyProc.running = true
        root.visible = false
    }

    function deleteItem(id) {
        delProc.command = ["bash", "-c", "echo " + id + " | cliphist delete"]
        delProc.running = true
        refetchTimer.running = true
    }

    function clearAll() {
        clearProc.running = true
        refetchTimer.running = true
    }

    Process {
        id: listProc
        command: ["bash", "-c", "cliphist list | head -100"]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.trim().split("\n")
                var result = []
                for (let i = 0; i < lines.length; i++) {
                    let line = lines[i]
                    if (line === "") continue
                    let tabIdx = line.indexOf("\t")
                    if (tabIdx === -1) continue
                    let id = line.substring(0, tabIdx)
                    let preview = line.substring(tabIdx + 1)
                    result.push({ id: id, text: preview })
                }
                root.items = result
                root.filterItems(root.searchText)
            }
        }
    }

    Process {
        id: copyProc
        command: ["bash", "-c", "echo"]
        running: false
    }

    Process {
        id: delProc
        command: ["bash", "-c", "echo"]
        running: false
    }

    Process {
        id: clearProc
        command: ["cliphist", "wipe"]
        running: false
    }

    Timer {
        id: refetchTimer
        interval: 300
        repeat: false
        onTriggered: root.loadItems()
    }

    onVisibleChanged: {
        if (visible) {
            root.loadItems()
            searchField.text = ""
            root.searchText = ""
            root.filterItems("")
            searchField.forceActiveFocus()
        }
    }

    CloseHandler {
        target: root
    }

    GlassSurface {
        id: clipboardBox
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom

        width: 600
        height: root.visible ? 420 : 0

        anchors.bottomMargin: root.visible ? 12 : -height - 20

        radius: 16
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        animateColor: true
        opacity: root.visible ? 1 : 0

        Behavior on height {
            NumberAnimation {
                duration: Theme.motionLayout
                easing.type: Easing.OutCubic
            }
        }

        Behavior on anchors.bottomMargin {
            NumberAnimation {
                duration: Theme.motionLayout
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFeedback } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "󰅇"
                    color: Theme.accent
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((18) * FontConfig.scale)}

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Буфер обмена", "Clipboard")
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((16) * FontConfig.scale)
                    font.bold: true
                }

                Text {
                    text: "󰆴"
                    color: clearArea.containsMouse ? Theme.red : Theme.overlay
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((15) * FontConfig.scale)
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    MouseArea {
                        id: clearArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.clearAll()
                    }
                }

                Text {
                    text: "󰅖"
                    color: closeArea.containsMouse ? Theme.red : Theme.overlay
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((16) * FontConfig.scale)
                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.visible = false
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                radius: 8
                color: Theme.chipFill

                TextField {
                    id: searchField
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    placeholderText: I18n.t("Поиск...", "Search…")
                    placeholderTextColor: Theme.fgMuted
                    color: Theme.fg
                    font.family: FontConfig.family
                    font.pixelSize: Math.round((13) * FontConfig.scale)
                    background: null
                    focus: true
                    selectByMouse: true

                    onTextChanged: {
                        root.searchText = text
                        root.filterItems(text)
                    }

                    Keys.onPressed: (event) => {
                        if (event.key === Qt.Key_Escape) {
                            root.visible = false
                            event.accepted = true
                        }
                    }
                }
            }

            Flickable {
                id: itemsList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: itemsWrap.height + 8

                Item {
                    id: itemsWrap
                    width: parent.width
                    height: itemsGrid.tileRows * itemsGrid.tileH + Math.max(0, itemsGrid.tileRows - 1) * 10

                    GridLayout {
                        id: itemsGrid
                        anchors.top: parent.top
                        width: parent.width
                        readonly property int tileW: 178
                        readonly property int tileH: 82
                        readonly property int gap: 10
                        readonly property int cols: Math.max(1, Math.min(rep.count, Math.floor((width + gap) / (tileW + gap))))
                        readonly property int tileRows: Math.ceil(rep.count / cols)
                        columns: cols
                        columnSpacing: cols > 1 ? (width - cols * tileW) / (cols - 1) : 0
                        rowSpacing: gap

                        Repeater {
                            id: rep
                            model: root.filteredItems

                            delegate: Rectangle {
                                id: clipTile
                                required property var modelData
                                required property int index

                                Layout.alignment: Qt.AlignHCenter
                                width: 178
                                height: 82
                                radius: 14
                                color: Theme.emphasis(false, false, hoverArea.containsMouse)
                                border.color: Theme.glassBorder
                                border.width: 1

                                Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                Text {
                                    id: deleteGlyph
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.top: parent.top
                                    anchors.topMargin: 6
                                    text: "󰆴"
                                    color: deleteArea.containsMouse ? Theme.red : (hoverArea.containsMouse ? Theme.accentInk : Theme.overlay)
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((14) * FontConfig.scale)
                                    Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                                    MouseArea {
                                        id: deleteArea
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.deleteItem(clipTile.modelData.id)
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.top: deleteGlyph.bottom
                                    anchors.topMargin: 4
                                    width: 158
                                    height: 38
                                    horizontalAlignment: Text.AlignHCenter
                                    text: {
                                        var t = clipTile.modelData.text
                                        if (t.length > 150) return t.substring(0, 150) + "..."
                                        return t
                                    }
                                    color: hoverArea.containsMouse ? Theme.accentInk : Theme.fg
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((10) * FontConfig.scale)
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    id: hoverArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.copyItem(clipTile.modelData.id)
                                    propagateComposedEvents: true
                                }
                            }
                        }
                    }
                }

                StatusMessage {
                    anchors.centerIn: parent
                    visible: root.filteredItems.length === 0
                    maxWidth: 300
                    icon: "󰅇"
                    title: root.searchText === "" ? I18n.t("История пуста", "History is empty") : I18n.t("Ничего не найдено", "No results")
                    hint: root.searchText === "" ? I18n.t("Скопируйте что-нибудь — записи появятся здесь", "Copy something to see it here") : I18n.t("Измените запрос или очистите поиск", "Change or clear your search")
                }
            }
        }
    }
}
