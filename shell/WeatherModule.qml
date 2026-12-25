import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    implicitWidth: weatherRow.implicitWidth
    // Include the real enlarged glyph metrics and the two-pixel optical
    // alignment offset. A fixed 24px item can under-report its contents
    // at 150%, defeating the enclosing clock's fit decision.
    implicitHeight: Theme.glassEnabled ? Math.max(24, weatherRow.implicitHeight + 4) : 24

    property var popup: null
    property string weatherText: "--"
    property string condition: ""
    property string feelsLike: ""
    property string humidity: ""
    property string wind: ""
    property string location: ""
    property string city: ""
    property string lang: "ru"
    property bool loading: false
    property bool lastRequestFailed: false
    property double lastUpdated: 0

    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string weatherConfigPath: configDir + "/weather.json"
    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
    readonly property string defaultWeatherConfigPath: repoDir + "/weather.default.json"

    function refresh() {
        if (!weatherProc.running) weatherProc.running = true
    }

    // Only the requested six-field wttr response is usable. Error text and
    // partial replies are not a forecast and must not overwrite a good sample.
    function acceptForecast(response) {
        const parts = String(response || "").trim().split("|")
        if (parts.length !== 6) return false
        const value = parts.map(v => v.trim())
        if (!value[0] || !/^[+−-]?\d+(?:[.,]\d+)?\s*°(?:[CF])?$/i.test(value[1])) return false
        condition = value[0]
        weatherText = value[1]
        feelsLike = value[2]
        humidity = value[3]
        wind = value[4]
        location = value[5]
        lastUpdated = Date.now()
        return true
    }

    function weatherIcon(cond) {
        var c = (cond !== undefined ? cond : root.condition || "").toLowerCase()
        if (/гроз/.test(c)) return "󰙾"
        if (/сне[гж]|метел|ледян|ледов/.test(c)) return "󰖘"
        if (/дожд|ливн|ливе|морос/.test(c)) return "󰖗"
        if (/туман|дымк/.test(c)) return "󰖑"
        if (/переменн|местами облач/.test(c)) return "󰖕"
        if (/облач|пасмур/.test(c)) return "󰖐"
        if (/солнеч|ясно/.test(c)) return "󰖙"
        if (/ветр/.test(c)) return "󰖝"
        if (c.indexOf("thunder") !== -1 || c.indexOf("storm") !== -1) return "󰙾"
        if (c.indexOf("snow") !== -1 || c.indexOf("sleet") !== -1 || c.indexOf("blizzard") !== -1 || c.indexOf("ice") !== -1) return "󰖘"
        if (c.indexOf("rain") !== -1 || c.indexOf("drizzle") !== -1 || c.indexOf("shower") !== -1) return "󰖗"
        if (c.indexOf("fog") !== -1 || c.indexOf("mist") !== -1 || c.indexOf("haze") !== -1) return "󰖑"
        if (c.indexOf("partly") !== -1) return "󰖕"
        if (c.indexOf("cloud") !== -1 || c.indexOf("overcast") !== -1) return "󰖐"
        if (c.indexOf("sun") !== -1 || c.indexOf("clear") !== -1) return "󰖙"
        if (c.indexOf("wind") !== -1) return "󰖝"
        return "󰖐"
    }

    function lastUpdatedText() {
        if (!root.lastUpdated) return ""
        return Qt.formatDateTime(new Date(root.lastUpdated), "HH:mm")
    }

    function applyWeatherConfigText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        try {
            let obj = JSON.parse(text)
            if (!obj || typeof obj !== "object") return false
            if (obj.city !== undefined) root.city = String(obj.city)
            if (obj.lang !== undefined && String(obj.lang).trim() !== "") root.lang = String(obj.lang).trim()
            if (fromDefault) weatherSaveProc.save()
            return true
        } catch (e) {
            return false
        }
    }

    function loadDefaultWeatherConfig() {
        if (defaultWeatherConfigFile.preload) defaultWeatherConfigFile.reload()
        else defaultWeatherConfigFile.preload = true
    }

    FileView {
        id: weatherConfigFile
        path: root.weatherConfigPath
        preload: true
        printErrors: false
        onLoaded: {
            var txt = weatherConfigFile.text()
            if (!root.applyWeatherConfigText(txt, false)) {
                ConfigGuard.reportBroken("weather.json", txt)
                root.loadDefaultWeatherConfig()
            }
        }
        onLoadFailed: function(error) { root.loadDefaultWeatherConfig() }
    }

    FileView {
        id: defaultWeatherConfigFile
        path: root.defaultWeatherConfigPath
        preload: false
        printErrors: false
        onLoaded: { root.applyWeatherConfigText(defaultWeatherConfigFile.text(), true) }
    }

    Process {
        id: weatherSaveProc
        command: ["true"]
        running: false
        function save() {
            try {
                let obj = { city: root.city || "", lang: root.lang || "ru" }
                let dir = root.configDir
                let path = root.weatherConfigPath
                weatherSaveProc.command = ["bash", "-c", "mkdir -p \"$1\" && printf '%s' \"$2\" > \"$3\"", "sh", dir, JSON.stringify(obj), path]
                weatherSaveProc.running = true
            } catch (e) {}
        }
    }

    Process {
        id: weatherProc
        command: [
            "curl", "--silent", "--fail", "--max-time", "10",
            "https://wttr.in/" + encodeURIComponent(root.city || "") + "?M&format=%C|%t|%f|%h|%w|%l&lang=" + encodeURIComponent(root.lang || "ru")
        ]
        running: true

        onStarted: root.loading = true

        stdout: StdioCollector { id: forecast }
        onExited: (code, status) => {
            root.loading = false
            root.lastRequestFailed = code !== 0 || status !== 0 || !root.acceptForecast(forecast.text)
            if (root.lastRequestFailed && !root.lastUpdated) root.weatherText = "N/A"
        }
    }

    Timer {
        interval: 15 * 60 * 1000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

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

            Behavior on opacity { NumberAnimation { duration: Theme.motionEnter } }
            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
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
                if (typeof root.popup.toggleFromBar === "function") root.popup.toggleFromBar()
                else root.popup.togglePanel()
            }
        }
    }
}
