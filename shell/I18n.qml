pragma Singleton
import QtQuick

// Единая точка локализации: русские названия дней/месяцев, форматы даты и
// общие строки интерфейса. Новые пользовательские строки добавляйте сюда,
// чтобы не расползались английские подписи и разные варианты написания.
QtObject {
    id: root

    readonly property var months: [
        "Январь", "Февраль", "Март", "Апрель", "Май", "Июнь",
        "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"
    ]

    readonly property var monthsGenitive: [
        "января", "февраля", "марта", "апреля", "мая", "июня",
        "июля", "августа", "сентября", "октября", "ноября", "декабря"
    ]

    readonly property var monthsShort: [
        "янв", "фев", "мар", "апр", "мая", "июн",
        "июл", "авг", "сен", "окт", "ноя", "дек"
    ]

    readonly property var weekdaysShort: ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    readonly property var weekdaysFull: [
        "Воскресенье", "Понедельник", "Вторник", "Среда",
        "Четверг", "Пятница", "Суббота"
    ]

    readonly property string unknownDevice: "Неизвестное устройство"
    readonly property string openNetwork: "Открытая"
    readonly property string offline: "Нет сети"
    readonly property string headphones: "Наушники"
    readonly property string appFallback: "Приложение"
    readonly property string actionFallback: "Действие"
    readonly property string dark: "Тёмная"
    readonly property string light: "Светлая"
    readonly property string backend: "Источник"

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
