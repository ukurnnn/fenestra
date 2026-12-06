pragma Singleton
import QtQuick
import Quickshell.Io

// Текущие обои рабочего стола. Путь пишет ЦУ (страница «Цвета») в
// .last-wallpaper-path рядом с конфигом; оттуда же его читает awww.
// Нужен LiquidGlass для сэмплирования фона в шейдере преломления.
QtObject {
    id: root

    property string path: ""
    readonly property url url: root.path !== "" ? ("file://" + root.path) : ""
    readonly property bool available: root.path !== ""

    function apply(p) {
        if (typeof p === "string") root.path = p.trim()
    }

    property FileView wallFile: FileView {
        path: Qt.resolvedUrl(".last-wallpaper-path")
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root.apply(wallFile.text())
        onFileChanged: wallFile.reload()
    }

    Component.onCompleted: if (root.path === "") wallFile.reload()
}
