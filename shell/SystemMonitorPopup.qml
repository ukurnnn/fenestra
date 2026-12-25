pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "menuparts" as Parts

BarPopupWindow {
    id: root
    interactionItem: card
    interactionRadius: card.effectiveRadius
    WlrLayershell.namespace: "quickshell-systemmonitorpopup"
    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !root.nativeBackdropRequested && root.revealProgress > 0 ? card : null; radius: card.radius }
    }
    CloseHandler { target: root }

    readonly property bool observing: visible && !closing
    // First /proc/stat read establishes the baseline; it is not a measured zero.
    readonly property var cpuTrace: {
        const history = SystemStats.cpuHistory
        return history.length < SystemStats.historyLimit || SystemStats.sampleCount <= SystemStats.historyLimit
             ? history.slice(1) : history
    }
    readonly property bool cpuReady: cpuTrace.length > 0 && Number.isFinite(SystemStats.cpuUsage)
    readonly property bool memoryReady: SystemStats.ramTotalMb > 0 && Number.isFinite(SystemStats.ramUsage)
    readonly property string capacityLabel: {
        if (!memoryReady) return I18n.t("Нет данных о памяти", "Memory data unavailable")
        const locale = Qt.locale(I18n.english ? "en_US" : "ru_RU")
        const gib = n => (n / 1024).toLocaleString(locale, "f", 1)
        return gib(SystemStats.ramUsedMb) + I18n.t(" из ", " of ") + gib(SystemStats.ramTotalMb) + I18n.t(" ГиБ", " GiB")
    }
    readonly property color ink: Theme.readableInk(Theme.fg, Theme.bg)
    readonly property color subInk: Theme.readableInk(Theme.fgMuted, Theme.bg)
    readonly property color rule: Theme.glassTint(ink, 0.14)

    component Label: Text {
        font.family: FontConfig.family
        font.pixelSize: Math.round(13 * FontConfig.scale)
        color: root.ink
        textFormat: Text.PlainText
    }
    component MetricRow: ColumnLayout {
        id: metric
        required property string title
        required property string reading
        required property string description
        required property color accent
        required property var history
        property int ceiling: 100
        Accessible.role: Accessible.Grouping
        Accessible.name: title + ": " + reading
        Accessible.description: description
        spacing: 3
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Label {
                Layout.fillWidth: true
                text: metric.title
                font.weight: Font.DemiBold
                font.pixelSize: Math.round(14 * FontConfig.scale)
                wrapMode: Text.Wrap
            }
            Label {
                text: metric.reading
                font.weight: Font.DemiBold
                font.pixelSize: Math.round(18 * FontConfig.scale)
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: metric.width < 230 * FontConfig.scale ? 1 : 2
            columnSpacing: 12; rowSpacing: 3
            Label {
                Layout.fillWidth: true
                text: metric.description
                font.pixelSize: Math.round(12 * FontConfig.scale)
                color: root.subInk
                wrapMode: Text.Wrap
            }
            Parts.MonitorTrace {
                visible: metric.history.length > 0
                Layout.fillWidth: parent.columns === 1
                Layout.preferredWidth: 88 * Theme.popupWidthScale
                Layout.preferredHeight: 20 * Theme.popupWidthScale
                active: root.observing
                ink: Theme.readableInk(metric.accent, Theme.bg)
                slots: SystemStats.historyLimit; samples: metric.history; ceiling: metric.ceiling
            }
        }
    }

    BarPopupSurface {
        id: card
        host: root
        preferredWidth: 364
        preferredHeight: column.implicitHeight + 2 * Theme.popupInset
        readingSurface: true
        focus: true
        function scroll(amount) {
            view.contentY = Math.max(0, Math.min(Math.max(0, view.contentHeight - view.height), view.contentY + amount))
        }
        Keys.onDownPressed: scroll(30 * FontConfig.scale)
        Keys.onUpPressed: scroll(-30 * FontConfig.scale)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
                scroll(view.height * (event.key === Qt.Key_PageDown ? 1 : -1)); event.accepted = true
            } else if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                scroll(event.key === Qt.Key_Home ? -view.contentHeight : view.contentHeight); event.accepted = true
            }
        }

        Flickable {
            id: view
            anchors.fill: parent; anchors.margins: Theme.popupInset
            contentWidth: width
            contentHeight: column.implicitHeight
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ColumnLayout {
                id: column
                width: view.width
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: I18n.t("Системный монитор", "System monitor")
                        font.pixelSize: Math.round(17 * FontConfig.scale)
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                    Rectangle {
                        implicitWidth: Math.round(34 * Theme.popupWidthScale); implicitHeight: implicitWidth
                        radius: height / 2
                        color: closeAction.containsMouse ? Theme.chipFillHover : "transparent"
                        Label {
                            anchors.centerIn: parent
                            text: "×"; color: root.subInk
                            font.pixelSize: Math.round(21 * FontConfig.scale)
                            Accessible.ignored: true
                        }
                        Parts.BarPopupAction {
                            id: closeAction
                            label: I18n.t("Закрыть", "Close")
                            onTriggered: root.dismiss()
                        }
                    }
                }

                Rectangle {
                    id: hero
                    Layout.fillWidth: true
                    implicitHeight: heroGrid.implicitHeight + 24
                    radius: Theme.tileRadius
                    Accessible.role: Accessible.Grouping
                    Accessible.name: I18n.t("Процессор: ", "Processor: ") + cpuValue.text
                    Accessible.description: cpuSummary.text + ". " + sampleCountLabel.text
                    color: Qt.tint(Theme.surface, Theme.glassTint(Theme.accent, Theme.materialActive ? 0.12 : 0.09))
                    readonly property color foreground: Theme.readableInk(Theme.fg, color)
                    readonly property color secondary: Theme.readableInk(Theme.fgMuted, color)
                    readonly property color line: Theme.readableInk(Theme.accent, color)
                    GridLayout {
                        id: heroGrid
                        x: 14; y: 12; width: hero.width - 28
                        columns: width < 210 * FontConfig.scale ? 1 : 2
                        columnSpacing: 10; rowSpacing: 6
                        ColumnLayout {
                            spacing: 0
                            Label {
                                text: I18n.t("Процессор", "Processor")
                                color: hero.foreground
                                font.weight: Font.DemiBold
                            }
                            Label {
                                id: cpuValue
                                text: root.cpuReady ? Math.round(SystemStats.cpuUsage) + " %" : "—"
                                color: hero.foreground
                                font.pixelSize: Math.round(34 * FontConfig.scale)
                                font.weight: Font.DemiBold
                            }
                            Label {
                                id: cpuSummary
                                text: root.cpuReady ? I18n.t("Пик: ", "Peak: ") + Math.round(Math.max(...root.cpuTrace)) + " %"
                                                    : I18n.t("Нет замеров", "No samples")
                                color: hero.secondary
                                font.pixelSize: Math.round(11 * FontConfig.scale)
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Parts.MonitorTrace {
                                id: cpuPlot
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.round(46 * Theme.popupWidthScale)
                                active: root.observing
                                detailed: true
                                slots: SystemStats.historyLimit
                                samples: root.cpuTrace; ink: hero.line
                            }
                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignRight
                                id: sampleCountLabel
                                text: I18n.t("Замеры: ", "Samples: ") + root.cpuTrace.length
                                color: hero.secondary
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                            }
                        }
                    }
                }

                MetricRow {
                    id: ramRow
                    Layout.fillWidth: true
                    title: I18n.t("Память", "Memory")
                    reading: root.memoryReady ? Math.round(SystemStats.ramUsage) + " %" : "—"
                    description: root.capacityLabel
                    accent: Theme.accent2
                    history: root.memoryReady ? SystemStats.ramHistory : []
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.rule }
                MetricRow {
                    id: tempRow
                    Layout.fillWidth: true
                    title: I18n.t("Температура", "Temperature")
                    reading: SystemStats.tempAvailable ? Math.round(SystemStats.cpuTemp) + " °C" : "—"
                    // thermal_zone0 is not necessarily a CPU package sensor.
                    description: SystemStats.tempAvailable ? I18n.t("Термозона 0", "Thermal zone 0")
                                                           : I18n.t("Нет показаний датчика", "No sensor reading")
                    accent: Theme.orange
                    history: SystemStats.tempAvailable ? SystemStats.tempHistory : []
                    ceiling: 150
                }
            }
        }
    }
}
