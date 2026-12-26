pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ".."

Column {
    id: control
    objectName: "monitorPlacementChooser"
    required property var config
    required property var navigation
    property bool forDock: false
    property alias targets: targetGrid
    property alias options: optionsGrid
    readonly property var place: config.placement
    spacing: 7

    Text {
        width: parent.width
        text: I18n.t("На каком мониторе показывать", "Display on monitor")
        color: Theme.fg
        font.family: FontConfig.family
        font.pixelSize: Math.round(14 * FontConfig.scale)
        font.bold: true
    }
    CCChoiceGrid {
        id: targetGrid
        width: parent.width
        minTileWidth: Math.round(120 * FontConfig.scale)
        maxTileWidth: Math.round(195 * FontConfig.scale)
        maxColumns: 4
        tileHeight: Math.round(53 * FontConfig.scale)
        model: {
            const names = control.place.screens.map(s => s.name).filter(s => control.place.validName(s))
            if (control.place.onFallback && !names.includes(control.place.preferredOutput))
                names.push(control.place.preferredOutput)
            return [""].concat(names)
        }
        tileDelegate: CCAction {
            kind: CCAction.Choice
            required property string modelData
            required property int index
            Layout.preferredWidth: targetGrid.tileWidth
            Layout.preferredHeight: targetGrid.tileHeight
            active: control.place.preferredOutput === modelData
            keyboardFocused: control.navigation.isFocused(targetGrid, index)
            text: modelData || I18n.t("Авто", "Auto")
            subtext: !modelData ? (control.forDock ? I18n.t("По фокусу", "Follow focus")
                                                    : I18n.t("Первый экран", "First screen"))
                     : control.place.onFallback && active ? I18n.t("Отключён", "Disconnected") : ""
            onClicked: control.place.choose(modelData)
        }
    }
    CCTileGrid {
        id: optionsGrid
        width: parent.width
        minTileWidth: Math.round(142 * FontConfig.scale)
        maxTileWidth: Math.round(230 * FontConfig.scale)
        maxColumns: 2
        tileHeight: Math.round(54 * FontConfig.scale)
        model: control.forDock ? ["local"] : ["local", "visible"]
        tileDelegate: CCAction {
            kind: CCAction.Toggle
            required property string modelData
            required property int index
            Layout.preferredWidth: optionsGrid.tileWidth
            Layout.preferredHeight: optionsGrid.tileHeight
            active: modelData === "local" ? !!control.place.profile : control.config.effectiveEnabled
            enabled: modelData !== "local" || !!control.place.name
            keyboardFocused: control.navigation.isFocused(optionsGrid, index)
            text: modelData === "local" ? I18n.t("Свой профиль", "Monitor profile") : I18n.t("Показывать бар", "Show bar")
            subtext: modelData === "local" ? control.place.name : (active ? I18n.t("Да", "Yes") : I18n.t("Нет", "No"))
            onClicked: {
                if (modelData === "local") control.place.personalize(!control.place.profile)
                else control.config.setEnabled(!control.config.effectiveEnabled)
            }
        }
    }
    Text {
        width: parent.width
        color: Theme.fgMuted
        font.family: FontConfig.family
        font.pixelSize: Math.round(11 * FontConfig.scale)
        wrapMode: Text.WordWrap
        text: {
            const current = control.place.name || I18n.t("нет экрана", "no screen")
            const target = control.place.onFallback
                ? I18n.t("Ждём ", "Waiting for ") + control.place.preferredOutput + "; "
                  + I18n.t("временно используется ", "temporarily using ") + current + ". "
                : I18n.t("Текущий экран: ", "Current output: ") + current + ". "
            return target + (control.place.profile
                ? I18n.t("Край и видимость сохраняются для этого экрана.", "Edge and visibility are saved for this monitor.")
                : I18n.t("Край и видимость меняют общие настройки.", "Edge and visibility change the defaults."))
                + (control.forDock ? I18n.t(" Размер иконок сохраняется там же.", " Icon size uses the same scope.") : "")
        }
    }
}
