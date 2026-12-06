pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Активные обои рабочего стола — источник истины `awww query`
// (путь на выход опрашивается циклом раз в 5 секунд, без таймеров QML).
// Нужен LiquidGlass для сэмплирования фона в шейдере преломления.
// .last-wallpaper-path используется только как запасной вариант,
// если демон обоев не отвечает.
QtObject {
    id: root

    // Ключ — имя выхода (например, "DP-3"), значение — путь к файлу.
    property var outputs: ({})
    property string fallbackPath: ""

    readonly property bool available: Object.keys(root.outputs).length > 0 || root.fallbackPath !== ""

    function urlFor(screenName) {
        var p = root.pathFor(screenName)
        return p !== "" ? ("file://" + p) : ""
    }

    function pathFor(screenName) {
        if (screenName && root.outputs[screenName]) return root.outputs[screenName]
        var keys = Object.keys(root.outputs)
        if (keys.length > 0) return outputs[keys[0]]
        return root.fallbackPath
    }

    // Строка вида ": DP-3: 1920x1080, scale: 1, currently displaying: image: /path"
    function applyLine(line) {
        var parts = String(line).split("\u0001")
        var map = {}
        for (var i = 0; i < parts.length; i++) {
            var m = parts[i].match(/:\s*([^:]+):.*currently displaying: image: (.+)$/)
            if (m) map[m[1].trim()] = m[2].trim()
        }
        if (Object.keys(map).length > 0) root.outputs = map
    }

    // Долгоживущий опрос: одна строка за цикл, выходы склеены \x01.
    property Process queryLoop: Process {
        id: queryLoop
        command: ["bash", "-c", "while true; do awww query 2>/dev/null | tr '\\n' '\\001'; echo; sleep 5; done"]
        running: true
        stdout: SplitParser {
            onRead: function(data) { root.applyLine(data) }
        }
    }

    property FileView wallFile: FileView {
        path: Qt.resolvedUrl(".last-wallpaper-path")
        preload: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            var t = String(wallFile.text() || "").trim()
            if (t !== "") root.fallbackPath = t
        }
    }

    Component.onCompleted: wallFile.reload()
}
