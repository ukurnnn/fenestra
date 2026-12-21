pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import ".."

// Минимальные часы: только текст, без фона, рамки и иконок — как на
// экране входа. Мягкая тень вместо подложки для читаемости на любых обоях.
Item {
    id: root

    property bool alignRight: false
    property real uiScale: 1

    readonly property real textWidth: Math.max(timeText.implicitWidth, dateText.implicitWidth)

    // Маска ввода: только текстовый блок, клики мимо него идут сквозь.
    readonly property alias maskArea: maskItem

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Column {
        id: textCol
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 6

        // Тень вместо подложки: текст рендерится через layer, MultiEffect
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
            id: timeText
            width: textCol.width
            horizontalAlignment: root.alignRight ? Text.AlignRight : Text.AlignLeft
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((Math.round(80 * root.uiScale)) * FontConfig.scale)
            font.bold: true

            SequentialAnimation {
                id: timeChangeAnim
                NumberAnimation { target: timeText; property: "opacity"; to: 0; duration: Theme.motionDuration(70); easing.type: Easing.OutCubic }
                NumberAnimation { target: timeText; property: "opacity"; to: 1; duration: Theme.motionDuration(130); easing.type: Easing.OutCubic }
            }

            onTextChanged: if (!Theme.reducedMotion && root.visible) timeChangeAnim.restart()
        }

        Text {
            id: dateText
            width: textCol.width
            horizontalAlignment: root.alignRight ? Text.AlignRight : Text.AlignLeft
            text: I18n.dateFull(clock.date)
            color: Theme.fg
            opacity: 0.8
            font.family: FontConfig.family
            font.pixelSize: Math.round((Math.round(20 * root.uiScale)) * FontConfig.scale)}
    }

    // Плотная область под текстами (без пустых полей) для маски ввода.
    Item {
        id: maskItem
        x: root.alignRight ? root.width - root.textWidth : 0
        y: textCol.y
        width: root.textWidth
        height: textCol.implicitHeight
    }
}
