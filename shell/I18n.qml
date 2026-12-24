pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Единая точка локализации: русские названия дней/месяцев, форматы даты и
// общие строки интерфейса. Новые пользовательские строки добавляйте сюда,
// чтобы не расползались английские подписи и разные варианты написания.
Item {
    id: root
    visible: false
    property string language: "ru"
    readonly property bool english: language === "en"

    function t(ru, en) { return root.english ? en : ru }

    function select(code) {
        if (code !== "en" && code !== "ru") return
        root.language = code
        languageFile.setText(JSON.stringify({ language: code }) + "\n")
    }

    FileView {
        id: languageFile
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config"))
            + "/quickshell/language.json"
        preload: true
        printErrors: false
        atomicWrites: true
        onLoaded: {
            try {
                const code = JSON.parse(text()).language
                if (code === "en" || code === "ru") root.language = code
            } catch (e) { console.warn("Invalid language.json") }
        }
        onSaveFailed: error => console.warn("Cannot save language.json", error)
    }


    readonly property var months: [
        root.t("Январь", "January"), root.t("Февраль", "February"), root.t("Март", "March"), root.t("Апрель", "April"), root.t("Май", "May"), root.t("Июнь", "June"),
        root.t("Июль", "July"), root.t("Август", "August"), root.t("Сентябрь", "September"), root.t("Октябрь", "October"), root.t("Ноябрь", "November"), root.t("Декабрь", "December")
    ]

    readonly property var monthsGenitive: [
        root.t("января", "January"), root.t("февраля", "February"), root.t("марта", "March"), root.t("апреля", "April"), root.t("мая", "May"), root.t("июня", "June"),
        root.t("июля", "July"), root.t("августа", "August"), root.t("сентября", "September"), root.t("октября", "October"), root.t("ноября", "November"), root.t("декабря", "December")
    ]

    readonly property var monthsShort: [
        root.t("янв", "Jan"), root.t("фев", "Feb"), root.t("мар", "Mar"), root.t("апр", "Apr"), root.t("мая", "May"), root.t("июн", "Jun"),
        root.t("июл", "Jul"), root.t("авг", "Aug"), root.t("сен", "Sep"), root.t("окт", "Oct"), root.t("ноя", "Nov"), root.t("дек", "Dec")
    ]

    readonly property var weekdaysShort: [root.t("Пн", "Mon"), root.t("Вт", "Tue"), root.t("Ср", "Wed"), root.t("Чт", "Thu"), root.t("Пт", "Fri"), root.t("Сб", "Sat"), root.t("Вс", "Sun")]

    readonly property var weekdaysFull: [
        root.t("Воскресенье", "Sunday"), root.t("Понедельник", "Monday"), root.t("Вторник", "Tuesday"), root.t("Среда", "Wednesday"),
        root.t("Четверг", "Thursday"), root.t("Пятница", "Friday"), root.t("Суббота", "Saturday")
    ]

    readonly property string settingsTitle: root.t("Настройки", "Settings")
    readonly property string unknownDevice: root.t("Неизвестное устройство", "Unknown device")
    readonly property string openNetwork: root.t("Открытая", "Open")
    readonly property string offline: root.t("Нет сети", "Offline")
    readonly property string headphones: root.t("Наушники", "Headphones")
    readonly property string appFallback: root.t("Приложение", "Application")
    readonly property string actionFallback: root.t("Действие", "Action")
    readonly property string dark: root.t("Тёмная", "Dark")
    readonly property string light: root.t("Светлая", "Light")
    readonly property string backend: root.t("Источник", "Source")

    function pad2(n) {
        return n < 10 ? "0" + n : String(n)
    }

    function weekdayShort(d) {
        return weekdaysShort[(d.getDay() + 6) % 7]
    }

    // «Пн, 15 дек»
    function dateShort(d) {
        return weekdayShort(d) + ", " + d.getDate() + " " + monthsShort[d.getMonth()]
    }

    // «Понедельник, 15 декабря»
    function dateFull(d) {
        return weekdaysFull[d.getDay()] + ", " + d.getDate() + " " + monthsGenitive[d.getMonth()]
    }

    // «Понедельник, 15 декабря 2026»
    function dateLong(d) {
        return dateFull(d) + " " + d.getFullYear()
    }

    function time(d) {
        return pad2(d.getHours()) + ":" + pad2(d.getMinutes())
    }

    function timeSeconds(d) {
        return time(d) + ":" + pad2(d.getSeconds())
    }

    // Русские формы множественного числа: plural(2, ["минута", "минуты", "минут"])
    function plural(n, forms) {
        var a = Math.floor(Math.abs(n))
        var a10 = a % 10
        var a100 = a % 100
        if (a10 === 1 && a100 !== 11) return forms[0]
        if (a10 >= 2 && a10 <= 4 && (a100 < 12 || a100 > 14)) return forms[1]
        return forms[2]
    }
}
