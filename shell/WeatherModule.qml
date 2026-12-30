import QtQuick
import Quickshell

Item {
    id: root
    readonly property var hostPanel: root.QsWindow.window
    implicitWidth: weatherRow.implicitWidth
    // Include the real enlarged glyph metrics and the two-pixel optical
    // alignment offset. A fixed 24px item can under-report its contents
    // at 150%, defeating the enclosing clock's fit decision.
    implicitHeight: Theme.glassEnabled ? Math.max(24, weatherRow.implicitHeight + 4) : 24

    property var popup: null
    property bool monitoring: visible
    readonly property bool subscribed: monitoring
    Component.onCompleted: WeatherService.attach(root)
    Component.onDestruction: WeatherService.detach(root)

    readonly property string weatherText: WeatherService.weatherText
    readonly property string condition: WeatherService.condition
    readonly property string feelsLike: WeatherService.feelsLike
    readonly property string humidity: WeatherService.humidity
    readonly property string wind: WeatherService.wind
    readonly property string location: WeatherService.location
    readonly property string city: WeatherService.city
    readonly property string lang: WeatherService.lang
    readonly property bool loading: WeatherService.loading
    readonly property bool lastRequestFailed: WeatherService.lastRequestFailed
    readonly property double lastUpdated: WeatherService.lastUpdated
    function refresh() { WeatherService.refresh() }
    function weatherIcon(condition) { return WeatherService.weatherIcon(condition) }
    function lastUpdatedText() { return WeatherService.lastUpdatedText() }

    Row {
        id: weatherRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2
            text: root.weatherIcon()
            color: {
                const preferred = weatherMouse.containsMouse ? Theme.yellow
                    : root.loading && root.lastUpdated === 0 ? Theme.fgMuted : Theme.accent
                return Theme.glassEnabled ? Theme.barStatusInk(preferred) : preferred
            }
            font.family: FontConfig.family
            font.pixelSize: Math.round((15) * FontConfig.scale)
            opacity: root.loading ? 0.75 : 1.0

            Behavior on opacity { enabled: root.visible && Theme.motionEnabled; NumberAnimation { duration: Theme.motionEnter } }
            Behavior on color { enabled: root.visible && Theme.motionEnabled; ColorAnimation { duration: Theme.motionFeedback } }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2
            text: root.weatherText
            color: Theme.glassEnabled ? Theme.barStatusInk(Theme.fg) : Theme.fg
            font.family: FontConfig.family
            font.pixelSize: Math.round((13) * FontConfig.scale)}
    }

    MouseArea {
        id: weatherMouse
        anchors.fill: parent
        anchors.margins: -4
        hoverEnabled: true
        cursorShape: root.popup ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.popup) {
                if (typeof root.popup.toggleFromBar === "function") root.popup.toggleFromBar(root.hostPanel?.screen)
                else root.popup.togglePanel()
            }
        }
    }
}
