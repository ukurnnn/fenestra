pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import ".."

// Минимальная статистика CPU/RAM: только текст без фона, рамки и иконок —
// в одном стиле с минимальными часами. Мягкая тень вместо подложки для
// читаемости на любых обоях.
Item {
    id: root

    property bool alignRight: false
    property real uiScale: 1
    readonly property bool vertical: WidgetConfig.statsOrientation === "column"

    readonly property string cpuValue: Math.round(SystemStats.cpuUsage) + "%"
    readonly property string ramValue: Math.round(SystemStats.ramUsage) + "%"
    readonly property string ramLabel: {
        var used = SystemStats.ramUsedMb / 1024
        var total = SystemStats.ramTotalMb / 1024
        return I18n.t("ОЗУ ", "RAM ") + used.toFixed(1) + "/" + total.toFixed(1) + I18n.t(" ГБ", " GB")
    }

    // Маска ввода: только сам текст (у Row/Column плотные неявные размеры).
    readonly property alias maskArea: metricsHolder

    // Общая плотная ширина ячейки метрики: оба значения и подписи.
    readonly property real cellWidth: Math.max(cpuValueText.implicitWidth, cpuLabelText.implicitWidth,
                                               ramValueText.implicitWidth, ramLabelText.implicitWidth)

    // Контент прижат к нужному краю; сам holder — плотный, служит маской.
    Item {
        id: metricsHolder
        readonly property real contentWidth: root.vertical
            ? root.cellWidth
            : root.cellWidth * 2 + 28 * root.uiScale
        x: root.alignRight ? parent.width - contentWidth : 0
        y: (parent.height - height) / 2
        width: contentWidth
        height: ramLabelText.y + ramLabelText.height

        // Тень вместо подложки: контент рендерится через layer, MultiEffect
        // добавляет мягкую чёрную тень (паддинг под блюр — автоматически).
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowBlur: 0.9
            blurMax: 24
            shadowColor: Qt.rgba(0, 0, 0, 0.5)
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 2
        }

        Text {
            id: cpuValueText
            x: 0
            y: 0
            width: root.cellWidth
            horizontalAlignment: root.alignRight ? Text.AlignRight : Text.AlignLeft
            text: root.cpuValue
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((Math.round(48 * root.uiScale)) * FontConfig.scale)
            font.bold: true
        }

        Text {
            id: cpuLabelText
            x: 0
            y: cpuValueText.y + cpuValueText.height + 4 * root.uiScale
            width: root.cellWidth
            horizontalAlignment: root.alignRight ? Text.AlignRight : Text.AlignLeft
            text: I18n.t("ЦП", "CPU")
            color: Theme.fg
            opacity: 0.8
            font.family: FontConfig.family
            font.pixelSize: Math.round((Math.round(16 * root.uiScale)) * FontConfig.scale)}

        Text {
            id: ramValueText
            x: root.vertical ? 0 : root.cellWidth + 28 * root.uiScale
            y: root.vertical ? cpuLabelText.y + cpuLabelText.height + 20 * root.uiScale : 0
            width: root.cellWidth
            horizontalAlignment: root.alignRight ? Text.AlignRight : Text.AlignLeft
            text: root.ramValue
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((Math.round(48 * root.uiScale)) * FontConfig.scale)
            font.bold: true
        }

        Text {
            id: ramLabelText
            x: ramValueText.x
            y: ramValueText.y + ramValueText.height + 4 * root.uiScale
            width: root.cellWidth
            horizontalAlignment: root.alignRight ? Text.AlignRight : Text.AlignLeft
            text: root.ramLabel
            color: Theme.fg
            opacity: 0.8
            font.family: FontConfig.family
            font.pixelSize: Math.round((Math.round(16 * root.uiScale)) * FontConfig.scale)}
    }
}
