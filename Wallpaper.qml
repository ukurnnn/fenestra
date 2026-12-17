pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Активные обои рабочего стола для преломления на кромке стекла.
// Источник истины — `awww query` (один запрос при старте и после смены
// обоев из ЦУ); `.last-wallpaper-path` обновляется при выборе обоев и
// служит запасным вариантом, если демон обоев не отвечает.
QtObject {
    id: root

    // Ключ — имя выхода (например, "DP-3"), значение — путь к файлу.
    property var outputs: ({})
    property string fallbackPath: ""

    readonly property bool available: Object.keys(root.outputs).length > 0 || root.fallbackPath !== ""

    function urlFor(screenName) {
        var p = root.pathFor(screenName)
        return p !== "" ? ("file://" + encodeURI(p)) : ""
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
        if (Object.keys(map).length > 0 && JSON.stringify(map) !== JSON.stringify(root.outputs))
            root.outputs = map
    }

    function refresh() {
        if (!query.running) query.running = true
    }

    property Process query: Process {
        id: query
        command: ["bash", "-c",
            "if command -v awww >/dev/null 2>&1; then awww query 2>/dev/null | tr '\\n' '\\001'; fi"]
        running: false
        stdout: SplitParser {
            onRead: function(data) { root.applyLine(data) }
        }
    }

    property FileView wallFile: FileView {
        path: Qt.resolvedUrl(".last-wallpaper-path")
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root.readFile()
        onFileChanged: {
            root.readFile()
            root.refresh()
        }
    }

    function readFile() {
        var t = String(root.wallFile.text() || "").trim()
        if (t !== "") root.fallbackPath = t
    }

    Component.onCompleted: {
        root.wallFile.reload()
        root.refresh()
    }
}
