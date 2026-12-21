import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "player-selection.js" as PlayerSelection
import "controlcenter"

PanelWindow {
    id: root

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    visible: false
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Refraction follows the geometry of the layer, not its blur region.
    // Keep input, dialogs and the outside click target on the original overlay.
    readonly property bool useGlassLayer: Theme.controlCenterRefraction

    // Keep contrast local to the controls so the clear rim remains visible.
    readonly property color labelInk: useGlassLayer ? "#ffffff" : Theme.fg
    readonly property color detailInk: useGlassLayer ? "#eef3ff" : Theme.fgMuted
    readonly property color groupFill: useGlassLayer ? "#54081321" : Theme.chipFill

    LazyLoader {
        active: root.visible && root.useGlassLayer && panel.width > 0 && panel.height > 0
        PanelWindow {
            id: backing
            screen: root.screen
            anchors { top: true; left: true }
            margins { top: Math.round(panel.y); left: Math.round(panel.x) }
            implicitWidth: Math.round(panel.width)
            implicitHeight: Math.round(panel.height)
            exclusiveZone: 0
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            visible: false
            Component.onCompleted: {
                backing.WlrLayershell.namespace = "fenestra-controlcenter-glass"
                backing.visible = true
            }
        }
    }

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !root.useGlassLayer ? panel : null; radius: panel.radius }
    }

    property var panelWindow: null
    property var appLauncher: null
    property var clipboardMenu: null
    property var calendarPopup: null
    property var weatherPopup: null
    property var themeMenu: null
    property var powerMenu: null
    property var audioPopup: null
    property var networkPopup: null
    property var playerPopup: null
    property var networkModule: null
    property var weatherModule: null
    property var osd: null

    // Адаптивная высота панели: контент текущей страницы + «шапка» (заголовок,
    // разделитель, плитки быстрого доступа, подсказка Esc), максимум 640.
    readonly property var pageLoaders: [netLoader, audioLoader, displayLoader, notifLoader, btLoader, barLoader, dockLoader, widgetsLoader, colorsLoader, fontsLoader, updatesLoader, powerLoader, generalLoader]
    readonly property Loader activeLoader: {
        if (currentPage === "network") return netLoader
        if (currentPage === "audio") return audioLoader
        if (currentPage === "display") return displayLoader
        if (currentPage === "notifications") return notifLoader
        if (currentPage === "bluetooth") return btLoader
        if (currentPage === "bar") return barLoader
        if (currentPage === "dock") return dockLoader
        if (currentPage === "widgets") return widgetsLoader
        if (currentPage === "colors") return colorsLoader
        if (currentPage === "fonts") return fontsLoader
        if (currentPage === "updates") return updatesLoader
        if (currentPage === "power") return powerLoader
        if (currentPage === "general") return generalLoader
        return null
    }
    readonly property real activePageContentHeight: {
        var it = root.activeLoader ? root.activeLoader.item : null
        if (!it) return 0
        if (it.contentHeight !== undefined) return it.contentHeight
        return it.implicitHeight
    }
    // Всё, что в панели не является зоной страницы: внешние отступы, шапка,
    // разделитель, быстрые плитки, подсказка Esc и промежутки между ними.
    readonly property real pageChromeHeight: 24 + 4 * 12
        + headerRow.implicitHeight + 1 + quickGrid.implicitHeight + escHint.implicitHeight
    readonly property real pageAreaMaxHeight: Math.max(0, Math.min(640, root.height - 40) - root.pageChromeHeight)
    // Нижняя граница панели — фактическая высота сайдбара. Считаем её из
    // реальных implicitHeight заголовка и списка страниц, а не из числа
    // «примерно 500 px»: добавили страницу — панель выросла сама.
    // 24 — внутренние отступы сайдбара, ещё 24 — внешние отступы contentRow.
    readonly property real sidebarMinHeight: 24 + 24 + searchBox.height
        + sideTitle.implicitHeight + 1 + navCol.implicitHeight + 8 + sidebarCol.spacing * 4
    // Если контент страницы короче сайдбара, панель не «висит» с пустотой:
    // зона страницы забирает разницу, а подсказка Esc остаётся у нижнего края.
    readonly property real pageAreaMinHeight: Math.min(pageAreaMaxHeight, Math.max(0, root.sidebarMinHeight - root.pageChromeHeight))
    // Высота зоны страницы анимируется на самом pageArea (Behavior on height):
    // панель привязана к contentRow.implicitHeight и следует за ней каждый кадр,
    // поэтому контент и край панели двигаются синхронно и ничего не вылезает
    // за скруглённые углы. Окно (PanelWindow) фиксированное на весь экран и
    // прозрачное — layer-shell поверхность не ресайзится.
    readonly property real pageAreaHeight: Math.max(root.pageAreaMinHeight,
        Math.min(root.pageAreaMaxHeight, root.activePageContentHeight))

    // Поиск по настройкам: строка запроса + индекс «настройка → страница ЦУ».
    property string searchQuery: ""
    property int searchCursor: 0
    property bool searchFocused: false
    // `page` — id страницы, `label` — что найдётся, `kw` — синонимы для поиска.
    readonly property var searchIndex: [
        { page: "general", label: I18n.t("Меньше движения", "Reduce motion"), kw: "animation animations accessibility анимация анимации движение производительность" },
        { page: "general", label: I18n.t("Язык интерфейса", "Interface language"), kw: "language язык русский английский english ru en" },
        { page: "network", label: "Wi-Fi", kw: "вайфай беспроводная сеть wifi вкл выкл радио" },
        { page: "network", label: I18n.t("Wi-Fi сети", "Wi-Fi networks"), kw: "список доступные подключиться точка доступа" },
        { page: "network", label: I18n.t("Пароль Wi-Fi", "Wi-Fi password"), kw: "ввод пароля подключение сеть" },
        { page: "network", label: I18n.t("Скрытая сеть", "Hidden network"), kw: "hidden ssid подключиться" },
        { page: "network", label: I18n.t("Забыть сеть", "Forget network"), kw: "удалить подключение" },
        { page: "network", label: I18n.t("Сохранённые сети", "Saved networks"), kw: "профили известные подключения" },
        { page: "audio", label: I18n.t("Громкость", "Volume"), kw: "звук volume громче тише громкость" },
        { page: "audio", label: I18n.t("Микрофон", "Microphone"), kw: "mic mute заглушить источник" },
        { page: "audio", label: I18n.t("Вывод звука", "Audio output"), kw: "устройства вывода колонки наушники sink" },
        { page: "audio", label: I18n.t("Эквалайзер", "Equalizer"), kw: "eq настройка звука" },
        { page: "display", label: I18n.t("Яркость экрана", "Screen brightness"), kw: "brightness подсветка монитор" },
        { page: "display", label: I18n.t("Питание дисплея", "Display power"), kw: "таймаут гашение экрана" },
        { page: "display", label: I18n.t("Ночной режим", "Night mode"), kw: "night light тёплые цвета" },
        { page: "notifications", label: I18n.t("Уведомления", "Notifications"), kw: "нотификации всплывающие баннеры" },
        { page: "notifications", label: I18n.t("Не беспокоить (DND)", "Do not disturb (DND)"), kw: "dnd do not disturb тишина режим" },
        { page: "notifications", label: I18n.t("Расписание DND", "DND schedule"), kw: "расписание не беспокоить время" },
        { page: "notifications", label: I18n.t("История уведомлений", "Notification history"), kw: "журнал список лог" },
        { page: "bar", label: I18n.t("Стиль бара", "Bar style"), kw: "бар полоса панель острова style" },
        { page: "bar", label: I18n.t("Модули бара", "Bar modules"), kw: "модули порядок видимость настройка" },
        { page: "bar", label: I18n.t("Расположение модулей", "Module layout"), kw: "слева центр справа секции" },
        { page: "bar", label: I18n.t("Компактный режим бара", "Compact bar"), kw: "компакт кольца mini compact" },
        { page: "dock", label: I18n.t("Док", "Dock"), kw: "dock панель приложений нижняя" },
        { page: "dock", label: I18n.t("Размер дока", "Dock size"), kw: "иконки размер масштаб" },
        { page: "dock", label: I18n.t("Положение дока", "Dock position"), kw: "снизу слева справа позиция" },
        { page: "dock", label: I18n.t("Приложения в доке", "Dock apps"), kw: "закрепить порядок иконки" },
        { page: "widgets", label: I18n.t("Часы на рабочем столе", "Desktop clock"), kw: "виджет часы clock digital analog" },
        { page: "widgets", label: I18n.t("Размер часов", "Clock size"), kw: "масштаб часов размер" },
        { page: "widgets", label: I18n.t("Статистика", "Statistics"), kw: "виджет stats кольца график cpu ram" },
        { page: "widgets", label: I18n.t("Размер статистики", "Statistics size"), kw: "масштаб статистики размер" },
        { page: "widgets", label: I18n.t("Сбросить положение", "Reset position"), kw: "расположение виджетов reset" },
        { page: "colors", label: I18n.t("Тема", "Theme"), kw: "цвета палитра theme colors import export profile palette импорт экспорт профиль оформление" },
        { page: "colors", label: I18n.t("Стиль интерфейса", "Interface style"), kw: "стекло glass classic material ui материал стиль ui" },
        { page: "colors", label: I18n.t("Автоподбор цветов", "Automatic colors"), kw: "matugen обои waypaper динамическая палитра" },
        { page: "colors", label: I18n.t("Пресеты цветов", "Color presets"), kw: "catppuccin nord gruvbox dracula палитры" },
        { page: "colors", label: I18n.t("Размытие и прозрачность", "Blur and transparency"), kw: "blur auto contrast glass прозрачность стекло эффект автоконтраст" },
        { page: "fonts", label: I18n.t("Шрифт интерфейса", "Interface font"), kw: "шрифт fonts font typeface начертание" },
        { page: "fonts", label: I18n.t("Доступные шрифты", "Available fonts"), kw: "nerd font jetbrains fira hack список" },
        { page: "fonts", label: I18n.t("Размер шрифта", "Font size"), kw: "масштаб scale крупнее мельче" },
        { page: "fonts", label: I18n.t("Сбросить шрифт", "Reset font"), kw: "reset вернуть по умолчанию" },
        { page: "updates", label: I18n.t("Обновления системы", "System updates"), kw: "система updates пакеты pacman обновить" },
        { page: "updates", label: I18n.t("Проверить обновления", "Check for updates"), kw: "checkupdates проверка список пакетов" },
        { page: "updates", label: I18n.t("Обновить систему", "Update system"), kw: "upgrade pacman -Syu установка" },
        { page: "power", label: I18n.t("Профиль питания", "Power profile"), kw: "система system power profile производительность эконом" },
        { page: "power", label: I18n.t("Блокировка", "Lock screen"), kw: "lock экран заблокировать" },
        { page: "power", label: I18n.t("Выход и перезагрузка", "Sign out and restart"), kw: "logout reboot shutdown выключить" },
        { page: "general", label: I18n.t("Общие настройки", "General settings"), kw: "система общие информация" },
        { page: "general", label: I18n.t("Скриншоты и запись", "Screenshots and recording"), kw: "папка скриншотов запись экрана screenshot" },
        { page: "general", label: I18n.t("Устройство", "Device"), kw: "железо cpu ram gpu информация" },
        { page: "general", label: I18n.t("Раскладка клавиатуры", "Keyboard layout"), kw: "keyboard layout язык en ru" }
    ]
    readonly property var searchResults: {
        var q = root.searchQuery.toLowerCase().trim()
        if (q === "") return []
        var out = []
        var idx = root.searchIndex
        for (var i = 0; i < idx.length; i++) {
            var it = idx[i]
            if (it.label.toLowerCase().indexOf(q) !== -1
                    || it.kw.toLowerCase().indexOf(q) !== -1)
                out.push(it)
        }
        return out
    }
    onSearchQueryChanged: root.searchCursor = 0
    function labelForPage(id) {
        var entry = pages[pageIndex(id)]
        var group = entry.parentId ? pages[pageIndex(entry.parentId)] : entry
        return group.section ? group.section + "  ›  " + entry.label : entry.label
    }
    function gotoSearchResult(id) {
        selectPage(id)
    }
    function clearSearch() { root.searchQuery = "" }

    // Открывает ЦУ с уже введённым поисковым запросом (IPC `search`).
    function openSearch(query) {
        root.visible = true
        searchInput.text = query
        root.searchQuery = query
        searchInput.forceActiveFocus()
    }

    property string currentPage: "network"
    // Keep the active page warm. Release visited pages after the center closes.
    property var loadedPages: ({ network: true })
    Timer {
        interval: 15000
        running: !root.visible && Object.keys(root.loadedPages).length > 1
        onTriggered: root.loadedPages = ({ [root.currentPage]: true })
    }
    property string navZone: "sidebar"
    property int contentFocusIndex: 0
    property var sink: Pipewire.defaultAudioSink
    property var sinkAudio: sink ? sink.audio : null
    property var source: Pipewire.defaultAudioSource
    property var sourceAudio: source ? source.audio : null
    property var headphoneBatteries: []
    readonly property var nodes: {
        var n = Pipewire.nodes
        if (!n) return []
        var v = n.values !== undefined ? n.values : n
        return v || []
    }

    PwObjectTracker {
        objects: {
            var list = [root.sink, root.source]
            var n = root.nodes || []
            for (var i = 0; i < n.length; i++) list.push(n[i])
            return list
        }
    }
    property string netConnType: "none"
    property string netSsid: ""
    property int netSignal: -1
    property string netDevice: ""
    property string netIpAddr: ""
    property var netWifiNetworks: []
    property bool netScanning: false
    property bool netWifiEnabled: true
    property bool netActionBusy: false
    property string netPendingAction: ""
    property string netPendingSsid: ""
    property string netActionError: ""
    property bool wifiDialogOpen: false
    property string wifiDialogMode: "password"
    property string wifiDialogSsid: ""
    property string wifiDialogPassword: ""
    property string wifiDialogError: ""
    property bool wifiDialogBusy: false
    property bool themeTransfer: false
    property string lastThemePath: ""
    property string settingsStatus: ""
    property bool settingsStatusOk: true
    property string settingsDialogMode: ""
    property string settingsImportPath: ""
    property string settingsDialogError: ""
    property bool settingsBusy: false
    property string lastBackupPath: ""
    property bool notifScheduleDialogOpen: false
    property string notifScheduleStartEdit: "22:00"
    property string notifScheduleEndEdit: "08:00"
    property string notifScheduleError: ""
    property bool devInfoLoading: false
    property string devHost: ""
    property string devOs: ""
    property string devKernel: ""
    property string devArch: ""
    property double devUptimeSec: 0
    property string devCpu: ""
    property int devCpuCores: 0
    property int devCpuThreads: 0
    property double devRamTotalKb: 0
    property double devRamUsedKb: 0
    property int devRamPct: 0
    property double devSwapTotalKb: 0
    property double devSwapUsedKb: 0
    property int devSwapPct: 0
    property var devGpus: []
    property double devDiskUsedKb: 0
    property double devDiskTotalKb: 0
    property int devDiskPct: 0
    property var devTemps: []
    property real devGpuEdgeTemp: -1
    property real devGpuPowerW: -1
    property real devGpuSclkMhz: -1
    property real devGpuMclkMhz: -1
    property int devUpdatesCount: -1
    property var player: null
    property string mediaTitle: ""
    property string mediaArtist: ""
    property string mediaArt: ""
    property bool mediaPlaying: false
    property string activeColorPreset: ""
    property string wallpaperColorMode: "dark"
    property bool themeApplyBusy: false
    property string themeApplyStatus: ""
    property string themeApplyMessage: ""
    property string themeApplyName: ""
    property string themeWallpaperPath: ""
    readonly property string repoDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")
    readonly property string configHome: {
        var xdg = Quickshell.env("XDG_CONFIG_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.config")
    }
    readonly property string cacheHome: {
        var xdg = Quickshell.env("XDG_CACHE_HOME")
        return (xdg && xdg !== "") ? xdg : (Quickshell.env("HOME") + "/.cache")
    }
    readonly property string configDir: configHome + "/quickshell"
    readonly property string cacheDir: cacheHome + "/quickshell"
    readonly property string colorPresetsFile: configDir + "/color-presets.json"
    readonly property string defaultColorPresetsFile: repoDir + "/color-presets.default.json"
    readonly property string matugenColorsPath: configDir + "/matugen-colors.json"
    readonly property var stonePalette: {"bg": "#2d3033", "surface": "#36393d", "surface1": "#41454a", "overlay": "#949494", "fg": "#e8e8e6", "fgMuted": "#bdbdb8", "accent": "#6f9eb0", "accent2": "#aba884", "green": "#8faa84", "yellow": "#aba884", "orange": "#949494", "red": "#c07a7a", "mauve": "#6f9eb0"}
    readonly property var colorPresets: [
        { id: "wallpaper",        name: I18n.t("Автоподбор цветов", "Automatic colors"),  mode: "dynamic", kind: "wallpaper", seed: "#7aa2f7", swatches: ["#6c7086", "#b4befe", "#89b4fa"] },
        { id: "stone-trio",       name: "Stone Trio",         mode: "dark",    kind: "custom",   seed: "#6f9eb0", palette: {"bg": "#2d3033", "surface": "#36393d", "surface1": "#41454a", "overlay": "#949494", "fg": "#e8e8e6", "fgMuted": "#bdbdb8", "accent": "#6f9eb0", "accent2": "#aba884", "green": "#8faa84", "yellow": "#aba884", "orange": "#949494", "red": "#c07a7a", "mauve": "#6f9eb0"} },
        { id: "catppuccin-mocha", name: "Catppuccin Mocha",   mode: "dark",    seed: "#89b4fa", swatches: ["#6c7086", "#cba6f7", "#89b4fa"] },
        { id: "nord",             name: "Nord",               mode: "dark",    seed: "#88c0d0", swatches: ["#4c566a", "#b48ead", "#88c0d0"] },
        { id: "kanagawa",         name: "Kanagawa",           mode: "dark",    kind: "custom", seed: "#7E9CD8", palette: {"bg": "#1F1F28", "surface": "#2A2A37", "surface1": "#363646", "overlay": "#54546D", "fg": "#DCD7BA", "fgMuted": "#C8C093", "accent": "#7E9CD8", "accent2": "#957FB8", "green": "#98BB6C", "yellow": "#E6C384", "orange": "#FFA066", "red": "#E46876", "mauve": "#957FB8", "pink": "#D27E99", "teal": "#7AA89F", "sky": "#7FB4CA"} },
        { id: "gruvbox",          name: "Gruvbox",            mode: "dark",    seed: "#d79921", swatches: ["#928374", "#b8bb26", "#d79921"] },
        { id: "rose-pine",        name: "Rosé Pine",          mode: "dark",    seed: "#c4a7e7", swatches: ["#6e6a86", "#ebbcba", "#c4a7e7"] },
        { id: "dracula",          name: "Dracula",            mode: "dark",    seed: "#bd93f9", swatches: ["#6272a4", "#ff79c6", "#bd93f9"] },
        { id: "tokyo-night",      name: "Tokyo Night",        mode: "dark",    seed: "#7aa2f7", swatches: ["#565f89", "#bb9af7", "#7aa2f7"] },
        { id: "everforest",       name: "Everforest",         mode: "dark",    seed: "#a7c080", swatches: ["#5c6a72", "#a7c080", "#7fbbb3"] },
        { id: "solarized-dark",   name: "Solarized",          mode: "dark",    seed: "#268bd2", swatches: ["#586e75", "#2aa198", "#268bd2"] },
        { id: "peach",            name: "Peach",              mode: "dark",    seed: "#fab387", swatches: ["#9399b2", "#f5c2e7", "#fab387"] },
        { id: "red",              name: "Red",                mode: "dark",    seed: "#f38ba8", swatches: ["#9399b2", "#f9e2af", "#f38ba8"] },
        { id: "mono",             name: "Monochrome",         mode: "dark",    seed: "#808080", type: "scheme-monochrome", swatches: ["#585858", "#a0a0a0", "#808080"] },
        { id: "catppuccin-latte", name: "Catppuccin Latte",   mode: "light",   seed: "#1e66f5", swatches: ["#9ca0b0", "#8839ef", "#1e66f5"] },
        { id: "rose-pine-dawn",   name: "Rosé Pine Dawn",     mode: "light",   seed: "#907aa9", swatches: ["#9893a5", "#907aa9", "#d7827e"] },
        { id: "gruvbox-light",    name: "Gruvbox Light",      mode: "light",   seed: "#d79921", swatches: ["#928374", "#b57614", "#d79921"] },
        { id: "solarized-light",  name: "Solarized Light",    mode: "light",   seed: "#268bd2", swatches: ["#93a1a1", "#2aa198", "#268bd2"] },
        { id: "nord-light",       name: "Nord Light",         mode: "light",   seed: "#5e81ac", swatches: ["#4c566a", "#5e81ac", "#88c0d0"] },
        { id: "peach-light",      name: "Peach Light",        mode: "light",   seed: "#fe640b", swatches: ["#8c8fa1", "#f5c2e7", "#fe640b"] }
    ]

    readonly property var pages: [
        { id: "network", icon: "󰖩", label: I18n.t("Сеть", "Network") },
        { id: "audio", icon: "󰕾", label: I18n.t("Звук", "Sound") },
        { id: "display", icon: "󰃟", label: I18n.t("Дисплей", "Display") },
        { id: "notifications", icon: "󰂚", label: I18n.t("Уведомления", "Notifications") },
        { id: "bar", icon: "󰕰", label: I18n.t("Бар", "Bar") },
        { id: "dock", icon: "󰅒", label: I18n.t("Док", "Dock") },
        { id: "widgets", icon: "󰥔", label: I18n.t("Виджеты", "Widgets") },
        { id: "colors", icon: "󰏘", childIcon: "󰸌", label: I18n.t("Цвета", "Colors"), section: I18n.t("Тема", "Theme") },
        { id: "fonts", icon: "󰛖", label: I18n.t("Шрифты", "Fonts"), parentId: "colors" },
        { id: "power", icon: "󰍹", childIcon: "󰐥", label: I18n.t("Питание", "Power"), section: I18n.t("Система", "System") },
        { id: "updates", icon: "󰚰", label: I18n.t("Обновления", "Updates"), parentId: "power" },
        { id: "general", icon: "󰒓", label: I18n.t("Общие", "General") }
    ]

    // Stable page IDs serve search, IPC and the keyboard. Only the sidebar
    // collapses child pages into the corresponding section.
    readonly property var sections: pages.filter(p => !p.parentId)
    readonly property var currentEntry: pages[pageIndex(currentPage)]
    readonly property string sectionId: currentEntry.parentId || currentEntry.id
    readonly property var sectionEntry: pages[pageIndex(sectionId)]
    readonly property var sectionTabs: sectionEntry.section
        ? pages.filter(p => p.id === sectionId || p.parentId === sectionId) : []

    readonly property int menuHeight: Math.max(38, Math.round(30 * FontConfig.scale))
    property var expanded: ({})
    readonly property var menuRows: {
        const rows = []
        for (const section of sections) {
            if (section.section) {
                rows.push({ id: section.id, title: section.section, icon: section.icon, group: true })
                for (const child of pages.filter(p => p.id === section.id || p.parentId === section.id))
                    rows.push({ id: child.id, title: child.label, icon: child.childIcon || child.icon, parentId: section.id })
            } else {
                rows.push({ id: section.id, title: section.label, icon: section.icon })
            }
        }
        return rows
    }

    function setExpanded(id, open) {
        if (!!expanded[id] === open) return
        const next = Object.assign({}, expanded)
        next[id] = open
        expanded = next
        navFlick.revealingGroup = id
        revealTimeout.restart()
        Qt.callLater(() => navFlick.ensureActiveVisible(id))
    }

    function revealPage(id) {
        const page = pages[pageIndex(id)]
        if (page.parentId || page.section) setExpanded(page.parentId || id, true)
    }

    function selectPage(id) {
        revealPage(id)
        searchInput.text = ""
        root.searchQuery = ""
        root.navZone = "sidebar"
        root.currentPage = id
        keyHandler.forceActiveFocus()
    }

    function openPage(id) {
        for (var i = 0; i < pages.length; i++) {
            if (pages[i].id === id) {
                selectPage(id)
                visible = true
                return true
            }
        }
        return false
    }

    function openAndClose(target) {
        if (target) target.visible = true
        root.visible = false
    }

    function pageIndex(id) {
        for (var i = 0; i < pages.length; i++) if (pages[i].id === id) return i
        return 0
    }

    function netItemCount() { return 2 + (netWifiNetworks ? netWifiNetworks.length : 0) }
    function audioItemCount() { return 5 + outputNodes().length + inputNodes().length }
    function notifItemCount() { return 5 + (NotificationService.flatHistory ? NotificationService.flatHistory.length : 0) }
    function bluetoothItemCount() { return 3 + (BluetoothService.devices ? BluetoothService.devices.length : 0) }
    function barItemCount() { return 4 }
    function colorsItemCount() { return 5 + colorPresetsByMode("dark").length + colorPresetsByMode("light").length }

    function generalQuickColumns() {
        var item = generalLoader.item
        return item && item.quickColumns > 0 ? item.quickColumns : 5
    }
    function generalSettingsColumns() {
        var item = generalLoader.item
        return item && item.settingsColumns > 0 ? item.settingsColumns : 3
    }

    function contentCount(pageId) {
        if (pageId === "network") return netItemCount()
        if (pageId === "audio") return audioItemCount()
        if (pageId === "display") return 1
        if (pageId === "notifications") return notifItemCount()
        if (pageId === "bluetooth") return bluetoothItemCount()
        if (pageId === "bar") return barItemCount()
        if (pageId === "dock") return 5 + (DockConfig.availableApps || []).length
        if (pageId === "widgets") return 17
        if (pageId === "colors") return colorsItemCount()
        if (pageId === "fonts") return FontConfig.availableFonts.length + FontConfig.scalePresets.length + 1
        if (pageId === "updates") return 2 + (UpdatesService.packages ? UpdatesService.packages.length : 0)
        if (pageId === "power") return 5
        if (pageId === "general") return 12
        return 0
    }

    function clampContentFocus() {
        var c = contentCount(currentPage)
        if (c <= 0) { contentFocusIndex = 0; return }
        if (contentFocusIndex < 0) contentFocusIndex = 0
        if (contentFocusIndex >= c) contentFocusIndex = c - 1
    }

    function moveSidebar(delta) {
        var i = pageIndex(currentPage) + delta
        if (i < 0) i = pages.length - 1
        if (i >= pages.length) i = 0
        currentPage = pages[i].id
        contentFocusIndex = 0
        navZone = "sidebar"
    }

    function activateFocused() {
        var idx = contentFocusIndex
        if (currentPage === "network") {
            if (idx === 0) refreshNetwork()
            else if (idx === 1) openAndClose(networkPopup)
            else {
                var ni = idx - 2
                if (ni >= 0 && ni < netWifiNetworks.length) activateNetwork(netWifiNetworks[ni])
            }
        } else if (currentPage === "audio") {
            var outs = outputNodes()
            var ins = inputNodes()
            var inMuteIdx = 3 + outs.length
            var inStart = inMuteIdx + 1
            var openIdx = inStart + ins.length
            if (idx === 0) { if (sinkAudio) sinkAudio.muted = !sinkAudio.muted }
            else if (idx === 1) openAndClose(audioPopup)
            else if (idx >= 2 && idx < 2 + outs.length) setDefaultSink(outs[idx - 2])
            else if (idx === inMuteIdx) Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_SOURCE@", "toggle"])
            else if (idx >= inStart && idx < openIdx) setDefaultSource(ins[idx - inStart])
            else if (idx === openIdx) openAndClose(playerPopup)
        } else if (currentPage === "notifications") {
            if (idx === 0) NotificationService.toggleDnd()
            else if (idx === 1) NotificationService.dismissAll()
            else if (idx === 2) NotificationService.setScheduleEnabled(!NotificationService.scheduleEnabled)
            else if (idx === 3) NotificationService.setAllowUrgent(!NotificationService.allowUrgent)
            else if (idx === 4) openNotifScheduleDialog()
            else {
                var ni = idx - 5
                if (NotificationService.flatHistory && ni >= 0 && ni < NotificationService.flatHistory.length)
                    NotificationService.dismiss(NotificationService.flatHistory[ni].id)
            }
        } else if (currentPage === "bluetooth") {
            if (idx === 0) BluetoothService.togglePower()
            else if (idx === 1) BluetoothService.toggleScan()
            else if (idx === 2) { BluetoothService.refresh(); BluetoothService.refreshDevices() }
            else {
                var bi = idx - 3
                var bds = BluetoothService.devices || []
                if (bi >= 0 && bi < bds.length) {
                    if (bds[bi].connected) BluetoothService.disconnect(bds[bi].mac)
                    else BluetoothService.connect(bds[bi].mac)
                }
            }
        } else if (currentPage === "bar") {
            if (idx === 0) BarConfig.setStyle("islands")
            else if (idx === 1) BarConfig.setStyle("dynamic")
            else if (idx === 2) BarConfig.setStyle("monolithic")
            else if (idx === 3) BarConfig.setStyle("full")
        } else if (currentPage === "dock") {
            var positions = ["bottom", "left", "right", "top"]
            if (idx === 0) {
                var sizes = [28, 36, 44]
                var si = sizes.indexOf(DockConfig.iconSize)
                DockConfig.setIconSize(sizes[(si + 1) % sizes.length])
            } else if (idx >= 1 && idx <= positions.length) {
                DockConfig.setPosition(positions[idx - 1])
            } else {
                var apps = DockConfig.availableApps || []
                var ai = idx - 5
                if (ai >= 0 && ai < apps.length) {
                    var targetId = apps[ai].id
                    DockConfig.togglePin(targetId)
                    var fresh = DockConfig.availableApps || []
                    for (var k = 0; k < fresh.length; k++) {
                        if (DockConfig.canonicalPin(fresh[k].id) === DockConfig.canonicalPin(targetId)) {
                            contentFocusIndex = 5 + k
                            break
                        }
                    }
                }
            }
        } else if (currentPage === "widgets") {
            if (idx === 0) WidgetConfig.setClockStyle("digital")
            else if (idx === 1) WidgetConfig.setClockStyle("analog")
            else if (idx === 2) WidgetConfig.setStatsMode("rings")
            else if (idx === 3) WidgetConfig.setStatsMode("graph")
            else if (idx >= 4 && idx < 8) WidgetConfig.setClockPosition(WidgetConfig.positions[idx - 4])
            else if (idx >= 8 && idx < 12) WidgetConfig.setStatsPosition(WidgetConfig.positions[idx - 8])
            else if (idx === 12) WidgetConfig.setStatsOrientation("row")
            else if (idx === 13) WidgetConfig.setStatsOrientation("column")
            else if (idx === 14) WidgetConfig.setClockShowSeconds(!WidgetConfig.clockShowSeconds)
            else if (idx === 15) WidgetConfig.setClocksEnabled(!WidgetConfig.clocksEnabled)
            else if (idx === 16) WidgetConfig.setStatsEnabled(!WidgetConfig.statsEnabled)
        } else if (currentPage === "colors") {
            var dyn = colorPresetsByMode("dynamic")
            var darks = colorPresetsByMode("dark")
            var lights = colorPresetsByMode("light")
            if (idx === 0) Theme.setUiStyle("glass")
            else if (idx === 1) Theme.setUiStyle("classic")
            else if (idx === 2) Theme.setUiStyle("material")
            else if (idx === 3 && dyn.length > 0) {
                applyColorPreset(dyn[0])
            } else if (idx === 4) {
                wallpaperColorMode = (wallpaperColorMode === "dark" ? "light" : "dark")
                saveColorPresets()
                if (activeColorPreset === "wallpaper" && dyn.length > 0) applyColorPreset(dyn[0])
            } else {
                var ci = idx - 5
                if (ci >= 0 && ci < darks.length) applyColorPreset(darks[ci])
                else if (ci >= darks.length && ci < darks.length + lights.length) applyColorPreset(lights[ci - darks.length])
            }
        } else if (currentPage === "fonts") {
            var fnts = FontConfig.availableFonts
            var sp = FontConfig.scalePresets
            if (idx >= 0 && idx < fnts.length) FontConfig.setFamily(fnts[idx].family)
            else if (idx >= fnts.length && idx < fnts.length + sp.length) FontConfig.setScale(sp[idx - fnts.length])
            else if (idx === fnts.length + sp.length) FontConfig.reset()
        } else if (currentPage === "updates") {
            if (idx === 0) UpdatesService.refresh()
            else if (idx === 1) UpdatesService.upgrade()
        } else if (currentPage === "power") {
            var cmds = [
                { cmd: ["qs", "ipc", "call", "lock", "lock"], danger: false },
                { cmd: ["niri", "msg", "action", "quit", "-s"], danger: false },
                { cmd: ["systemctl", "suspend"], danger: false },
                { cmd: ["systemctl", "reboot"], danger: true },
                { cmd: ["systemctl", "poweroff"], danger: true }
            ]
            if (idx >= 0 && idx < cmds.length && !cmds[idx].danger) { root.visible = false; Quickshell.execDetached(cmds[idx].cmd) }
        } else if (currentPage === "general") {
            if (idx === 0) refreshDeviceInfo()
            else if (idx === 1) NiriService.nextLayout()
            else if (idx === 2) openAndClose(appLauncher)
            else if (idx === 3) openAndClose(clipboardMenu)
            else if (idx === 4) openAndClose(calendarPopup)
            else if (idx === 5) currentPage = "colors"
            else if (idx === 6) openAndClose(playerPopup)
            else if (idx === 7) openAndClose(powerMenu)
            else if (idx === 8) exportSettings()
            else if (idx === 9) openSettingsDialog("import")
            else if (idx === 10) openSettingsDialog("reset")
            else if (idx === 11) Theme.setReducedMotion(!Theme.reducedMotion)
        }
    }

    onVisibleChanged: {
        if (visible) {
            navZone = "sidebar"
            contentFocusIndex = 0
            searchQuery = ""
            searchInput.text = ""
            keyHandler.forceActiveFocus()
            if (currentPage === "network") refreshNetwork()
            if (currentPage === "audio") refreshBatteries()
            if (currentPage === "bluetooth") { BluetoothService.refresh(); BluetoothService.refreshDevices() }
            if (currentPage === "general") refreshDeviceInfo()
        } else {
            if (wifiDialogOpen) {
                wifiDialogOpen = false
                wifiDialogPassword = ""
                wifiDialogError = ""
                wifiDialogBusy = false
            }
            if (BluetoothService.scanning) BluetoothService.stopScan()
            if (settingsDialogMode !== "") {
                settingsDialogMode = ""
                settingsDialogError = ""
            }
            if (notifScheduleDialogOpen) {
                notifScheduleDialogOpen = false
                notifScheduleError = ""
                keyHandler.focus = true
            }
        }
    }

    onCurrentPageChanged: {
        revealPage(currentPage)
        contentFocusIndex = 0
        if (root.loadedPages[root.currentPage] !== true) {
            var lp = {}
            for (var k in root.loadedPages) lp[k] = root.loadedPages[k]
            lp[root.currentPage] = true
            root.loadedPages = lp
        }
        if (!visible) return
        if (currentPage === "network") refreshNetwork()
        if (currentPage === "audio") refreshBatteries()
        if (currentPage === "bluetooth") { BluetoothService.refresh(); BluetoothService.refreshDevices() }
        if (currentPage === "general") refreshDeviceInfo()
    }
    function batteryIcon(percent) {
        var p = Math.max(0, Math.min(100, percent))
        if (p >= 95) return "󰥈"
        if (p >= 85) return "󰥆"
        if (p >= 75) return "󰥅"
        if (p >= 65) return "󰥄"
        if (p >= 55) return "󰥃"
        if (p >= 45) return "󰥂"
        if (p >= 35) return "󰥁"
        if (p >= 25) return "󰥀"
        if (p >= 15) return "󰤿"
        if (p >= 5)  return "󰤾"
        return "󰥇"
    }
    function batteryColor(percent) {
        if (percent <= 15) return Theme.red
        if (percent <= 30) return Theme.orange
        return Theme.green
    }
    function refreshBatteries() { batteryProc.running = true }
    function refreshDeviceInfo() {
        deviceInfoProc.running = true
        devSensorsProc.running = true
        devUpdatesProc.running = true
    }
    function formatKb(kb) {
        if (!kb || kb <= 0) return "0"
        var kib = Number(kb)
        var mib = kib / 1024
        var gib = mib / 1024
        if (gib >= 1) return gib.toFixed(gib >= 10 ? 1 : 2) + I18n.t(" ГиБ", " GiB")
        if (mib >= 1) return mib.toFixed(mib >= 10 ? 0 : 1) + I18n.t(" МиБ", " MiB")
        return Math.round(kib) + I18n.t(" КиБ", " KiB")
    }
    function formatUptimeSec(sec) {
        sec = Math.max(0, Math.floor(Number(sec) || 0))
        var d = Math.floor(sec / 86400)
        var h = Math.floor((sec % 86400) / 3600)
        var m = Math.floor((sec % 3600) / 60)
        var parts = []
        if (d > 0) parts.push(d + I18n.t(" д", " d"))
        if (h > 0 || d > 0) parts.push(h + I18n.t(" ч", " h"))
        parts.push(m + I18n.t(" мин", " min"))
        return parts.join(" ")
    }
    function deviceUsageColor(pct) {
        pct = Number(pct) || 0
        if (pct >= 90) return Theme.red
        if (pct >= 75) return Theme.orange
        return Theme.accent
    }
    function nodeName(node) {
        if (!node) return I18n.unknownDevice
        return node.description || node.nickname || node.name || I18n.unknownDevice
    }
    function isOutputNode(node) {
        if (!node) return false
        var t = (node.type || "").toString()
        var n = (node.name || "").toString().toLowerCase()
        return t.indexOf("Sink") !== -1 || n.indexOf("sink") !== -1
    }
    function isInputNode(node) {
        if (!node) return false
        var t = (node.type || "").toString()
        var n = (node.name || "").toString().toLowerCase()
        return t.indexOf("Source") !== -1 || n.indexOf("source") !== -1
    }
    function outputNodes() {
        var out = [], list = root.nodes || []
        for (var i = 0; i < list.length; i++) {
            var n = list[i]
            if (isOutputNode(n) && !isInputNode(n)) out.push(n)
        }
        return out
    }
    function inputNodes() {
        var out = [], list = root.nodes || []
        for (var i = 0; i < list.length; i++) {
            var n = list[i]
            if (isInputNode(n) && !isOutputNode(n)) out.push(n)
        }
        return out
    }
    function streamNodes() {
        var out = [], list = root.nodes || []
        for (var i = 0; i < list.length; i++) {
            var n = list[i]
            if (!n || !n.audio || !n.isStream) continue
            if (n.isSink || n.isSource) continue
            var name = (n.name || "").toString().toLowerCase()
            if (name.indexOf("monitor") !== -1) continue
            out.push(n)
        }
        return out
    }
    function streamLabel(n) {
        if (!n) return I18n.t("Приложение", "Application")
        try {
            if (n.properties) {
                var p = n.properties
                var app = p["application.name"] || p["node.name"] || ""
                var media = p["media.name"] || ""
                if (app !== "" && media !== "" && app !== media) return app + " · " + media
                if (app !== "") return app
                if (media !== "") return media
            }
        } catch (e) {}
        return n.description || n.nickname || n.name || I18n.t("Приложение", "Application")
    }
    function setDefaultSink(node) {
        if (!node) return
        try { if (Pipewire.preferredDefaultAudioSink !== undefined) { Pipewire.preferredDefaultAudioSink = node; return } } catch (e) {}
        try { if (node.isDefault !== undefined) node.isDefault = true } catch (e2) {}
    }
    function setDefaultSource(node) {
        if (!node) return
        try { if (Pipewire.preferredDefaultAudioSource !== undefined) { Pipewire.preferredDefaultAudioSource = node; return } } catch (e) {}
        try { if (node.isDefault !== undefined) node.isDefault = true } catch (e2) {}
    }
    function netSignalIcon(sig) {
        if (sig >= 75) return "󰤨"
        if (sig >= 50) return "󰤥"
        if (sig >= 25) return "󰤢"
        if (sig >= 0) return "󰤟"
        return "󰤯"
    }
    function refreshNetwork() {
        netStatusProc.running = true
        netScanProc.running = true
        root.netScanning = true
    }
    function toggleWifiRadio() {
        wifiToggleProc.command = ["bash", "-lc", "nmcli radio wifi " + (root.netWifiEnabled ? "off" : "on")]
        wifiToggleProc.running = true
    }
    function isOpenWifi(net) {
        if (!net) return false
        var sec = ((net.security || "") + "").trim().toLowerCase()
        return sec === "" || sec === "--" || sec === "none"
    }
    function openWifiDialog(mode, ssid) {
        root.wifiDialogMode = mode
        root.wifiDialogSsid = mode === "hidden" ? "" : (ssid || "")
        root.wifiDialogPassword = ""
        root.wifiDialogError = ""
        root.wifiDialogBusy = false
        root.wifiDialogOpen = true
        root.netActionError = ""
        keyHandler.focus = false
    }
    function closeWifiDialog() {
        if (root.wifiDialogBusy) return
        root.wifiDialogOpen = false
        root.wifiDialogPassword = ""
        root.wifiDialogError = ""
        keyHandler.focus = true
        keyHandler.forceActiveFocus()
    }
    function submitWifiDialog() {
        if (root.wifiDialogBusy) return
        var ssid = (root.wifiDialogSsid || "").trim()
        if (ssid === "") { root.wifiDialogError = I18n.t("Введите имя сети", "Enter the network name"); return }
        var pass = root.wifiDialogPassword
        if (root.wifiDialogMode !== "hidden" && pass === "") { root.wifiDialogError = I18n.t("Введите пароль", "Enter the password"); return }
        root.wifiDialogError = ""
        root.runNetAction("connect", ssid, pass, root.wifiDialogMode === "hidden")
    }
    function activateNetwork(net) {
        if (!net || root.netActionBusy) return
        if (net.inUse) {
            root.runNetAction("disconnect", net.savedName || net.ssid || root.netSsid, "", false)
        } else if (net.saved) {
            root.runNetAction("up", net.savedName || net.ssid, "", false)
        } else if (root.isOpenWifi(net)) {
            root.runNetAction("connect", net.ssid, "", false)
        } else {
            root.openWifiDialog("password", net.ssid)
        }
    }
    function forgetCurrentNetwork() {
        if (root.netActionBusy || root.netConnType !== "wifi" || root.netSsid === "") return
        root.runNetAction("forget", root.netSsid, "", false)
    }
    function runNetAction(kind, ssid, password, hidden) {
        if (root.netActionBusy) return
        ssid = (ssid || "").trim()
        if (ssid === "" && kind !== "disconnect") return
        root.netActionBusy = true
        root.netPendingAction = kind
        root.netPendingSsid = ssid
        root.netActionError = ""
        var cmd
        if (kind === "connect") {
            cmd = ["nmcli", "-w", "20", "dev", "wifi", "connect", ssid]
            if (password !== "") cmd = cmd.concat(["password", password])
            if (hidden) cmd = cmd.concat(["hidden", "yes"])
        } else if (kind === "up") {
            cmd = ["nmcli", "-w", "20", "connection", "up", "id", ssid]
        } else if (kind === "disconnect") {
            cmd = ["nmcli", "device", "disconnect", root.netDevice || "wlan0"]
        } else if (kind === "forget") {
            cmd = ["nmcli", "connection", "delete", "id", ssid]
        } else {
            root.netActionBusy = false
            root.netPendingAction = ""
            root.netPendingSsid = ""
            return
        }
        var fromDialog = root.wifiDialogOpen && kind === "connect"
        if (fromDialog) root.wifiDialogBusy = true
        netActionProc.kind = kind
        netActionProc.targetSsid = ssid
        netActionProc.fromDialog = fromDialog
        netActionProc.command = cmd
        netActionProc.running = true
    }
    function exportSettings(themeOnly = false) {
        if (root.settingsBusy) return
        root.themeTransfer = themeOnly
        root.settingsBusy = true
        root.settingsStatus = ""
        settingsProc.kind = "export"
        settingsProc.command = ["python3", root.repoDir + "/tools/settings-backup.py", themeOnly ? "export-theme" : "export", root.configDir, root.repoDir]
        settingsProc.running = true
    }
    function openSettingsDialog(mode) {
        if (root.settingsBusy || root.wifiDialogOpen) return
        root.themeTransfer = mode === "import-theme"
        root.settingsDialogMode = mode === "reset" ? "reset" : "import"
        root.settingsDialogError = ""
        root.settingsStatus = ""
        if (root.settingsDialogMode === "import") root.settingsImportPath = root.themeTransfer ? root.lastThemePath : root.lastBackupPath
    }
    function closeSettingsDialog() {
        if (root.settingsBusy) return
        root.settingsDialogMode = ""
        root.settingsDialogError = ""
        keyHandler.focus = true
        keyHandler.forceActiveFocus()
    }
    function confirmSettingsDialog() {
        if (root.settingsBusy) return
        if (root.settingsDialogMode === "import") {
            var p = (root.settingsImportPath || "").trim()
            if (p === "") { root.settingsDialogError = I18n.t("Укажите путь к файлу", "Enter a file path"); return }
            root.settingsDialogError = ""
            root.settingsBusy = true
            settingsProc.kind = "import"
            settingsProc.command = ["python3", root.repoDir + "/tools/settings-backup.py", root.themeTransfer ? "import-theme" : "import", p, root.configDir, root.repoDir]
            settingsProc.running = true
        } else if (root.settingsDialogMode === "reset") {
            root.settingsDialogError = ""
            root.settingsBusy = true
            settingsProc.kind = "reset"
            settingsProc.command = ["python3", root.repoDir + "/tools/settings-backup.py", "reset", root.configDir, root.repoDir]
            settingsProc.running = true
        }
    }
    function settingsImportErrorText(code) {
        if (code === 2) return I18n.t("Файл не найден", "File not found")
        if (code === 3) return I18n.t("Файл повреждён: некорректный JSON", "Invalid JSON file")
        if (code === 4) return I18n.t("Это не резервная копия настроек Fenestra", "Invalid Fenestra backup")
        if (code === 5) return I18n.t("Не удалось записать настройки", "Could not write settings")
        if (code === 6) return I18n.t("Не удалось сохранить файл", "Could not save file")
        return I18n.t("Не удалось выполнить операцию", "Operation failed")
    }
    function openNotifScheduleDialog() {
        if (root.notifScheduleDialogOpen) return
        root.notifScheduleStartEdit = NotificationService.scheduleStart
        root.notifScheduleEndEdit = NotificationService.scheduleEnd
        root.notifScheduleError = ""
        root.notifScheduleDialogOpen = true
        keyHandler.focus = false
    }
    function closeNotifScheduleDialog() {
        if (!root.notifScheduleDialogOpen) return
        root.notifScheduleDialogOpen = false
        root.notifScheduleError = ""
        keyHandler.focus = true
        keyHandler.forceActiveFocus()
    }
    function confirmNotifScheduleDialog() {
        var s = (root.notifScheduleStartEdit || "").trim()
        var e = (root.notifScheduleEndEdit || "").trim()
        if (!NotificationService.validTime(s) || !NotificationService.validTime(e)) {
            root.notifScheduleError = I18n.t("Укажите время в формате ЧЧ:ММ", "Enter a time in HH:MM format")
            return
        }
        if (s === e) {
            root.notifScheduleError = I18n.t("Время начала и конца не должно совпадать", "Start and end times must differ")
            return
        }
        if (!NotificationService.setScheduleRange(s, e)) {
            root.notifScheduleError = I18n.t("Не удалось сохранить расписание", "Could not save schedule")
            return
        }
        root.notifScheduleError = ""
        root.notifScheduleDialogOpen = false
        keyHandler.focus = true
        keyHandler.forceActiveFocus()
    }
    function netPendingText() {
        if (!root.netActionBusy) return ""
        if (root.netPendingAction === "connect" || root.netPendingAction === "up")
            return root.netPendingSsid !== "" ? I18n.t("Подключение к «", "Connecting to «") + root.netPendingSsid + "»…" : I18n.t("Подключение…", "Connecting…")
        if (root.netPendingAction === "disconnect") return I18n.t("Отключение…", "Disconnecting…")
        if (root.netPendingAction === "forget") return I18n.t("Удаление профиля сети…", "Removing network profile…")
        return ""
    }
    function netErrorText(raw, kind) {
        var t = (raw || "").toLowerCase()
        if (t.indexOf("secrets were required") !== -1 || t.indexOf("no secrets") !== -1 ||
            t.indexOf("invalid") !== -1 || t.indexOf("password") !== -1 ||
            t.indexOf("802.1x") !== -1 || t.indexOf("wpa") !== -1 || t.indexOf("psk") !== -1)
            return I18n.t("Неверный пароль", "Incorrect password")
        if (t.indexOf("no network with ssid") !== -1 || t.indexOf("not found") !== -1 ||
            t.indexOf("no such") !== -1)
            return I18n.t("Сеть не найдена", "Network not found")
        if (t.indexOf("unknown connection") !== -1)
            return kind === "forget" ? I18n.t("Не удалось забыть сеть", "Could not forget network") : I18n.t("Сеть не найдена", "Network not found")
        if (t.indexOf("timeout") !== -1 || t.indexOf("timed out") !== -1)
            return I18n.t("Истекло время ожидания подключения", "Connection timed out")
        if (t.indexOf("networkmanager is not running") !== -1 || t.indexOf("network manager is not running") !== -1)
            return I18n.t("Служба NetworkManager не запущена", "NetworkManager is not running")
        if (t.indexOf("not authorized") !== -1 || t.indexOf("permission") !== -1)
            return I18n.t("Недостаточно прав", "Permission denied")
        if (t.indexOf("no wi-fi device") !== -1 || t.indexOf("no wifi device") !== -1)
            return I18n.t("Wi-Fi адаптер не найден", "Wi-Fi adapter not found")
        if (kind === "forget") return I18n.t("Не удалось забыть сеть", "Could not forget network")
        if (kind === "disconnect") return I18n.t("Не удалось отключиться от сети", "Could not disconnect")
        if (kind === "up") return I18n.t("Не удалось подключиться к сохранённой сети", "Could not connect to saved network")
        return I18n.t("Не удалось подключиться к сети", "Could not connect")
    }
    function finishNetAction(exitCode, raw) {
        var kind = netActionProc.kind
        var fromDialog = netActionProc.fromDialog
        root.netActionBusy = false
        root.netPendingAction = ""
        root.netPendingSsid = ""
        if (exitCode === 0) {
            if (root.wifiDialogOpen) {
                root.wifiDialogOpen = false
                root.wifiDialogPassword = ""
                root.wifiDialogError = ""
                root.wifiDialogBusy = false
                keyHandler.focus = true
                keyHandler.forceActiveFocus()
            }
            root.netActionError = ""
            root.refreshNetwork()
            return
        }
        var msg = root.netErrorText(raw, kind)
        if (fromDialog && root.wifiDialogOpen) {
            root.wifiDialogBusy = false
            root.wifiDialogError = msg
        } else {
            root.netActionError = msg
            root.refreshNetwork()
        }
    }
    function applyColorPreset(preset) {
        if (!preset) return
        root.activeColorPreset = preset.id || ""
        root.themeApplyName = preset.name || preset.id || ""
        root.themeApplyBusy = true
        root.themeApplyStatus = ""
        root.themeApplyMessage = I18n.t("Применение: ", "Applying: ") + root.themeApplyName + "..."
        var out = root.matugenColorsPath
        if (preset.kind === "custom" && preset.palette) {
            root.themeWallpaperPath = ""
            try {
                var jsonPal = JSON.stringify(preset.palette).replace(/'/g, "'\\''")
                var dir = root.configDir.replace(/'/g, "'\\''")
                var outPath = out.replace(/'/g, "'\\''")
                matugenApplyProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + jsonPal + "' > '" + outPath + "'"]
                matugenApplyProc.running = true
            } catch (e) {
                root.themeApplyBusy = false
                root.themeApplyStatus = "error"
                root.themeApplyMessage = I18n.t("Ошибка подготовки палитры", "Could not prepare palette")
            }
        } else if (preset.kind === "wallpaper") {
            var mode = root.wallpaperColorMode || "dark"
            root.themeWallpaperPath = ""
            var cmdStr = "set -e; cfg=\"$HOME/.config/waypaper/config.ini\"; wp=''; " +
                         "if [ -f \"$cfg\" ]; then " +
                         "  wp=$(awk -F= 'BEGIN{IGNORECASE=1} /^[[:space:]]*wallpaper[[:space:]]*=/{val=substr($0,index($0,\"=\")+1); gsub(/^[ \\t\\r]+|[ \\t\\r]+$/, \"\", val); print val}' \"$cfg\" 2>/dev/null | tail -n1); " +
                         "fi; " +
                         "if [ -n \"$wp\" ]; then wp=\"${wp/#\\~/$HOME}\"; fi; " +
                         "if [ -z \"$wp\" ] || [ ! -f \"$wp\" ]; then " +
                         "  wp=$(find \"$HOME/Pictures/wallpapers\" \"$HOME/Pictures/Wallpapers\" \"$HOME/Загрузки/Wallpapers\" \"$HOME/wallpapers\" -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) 2>/dev/null | head -n 1); " +
                         "fi; " +
                         "if [ -n \"$wp\" ] && [ -f \"$wp\" ]; then " +
                         "  printf '%s' \"$wp\" > \"$HOME/.config/quickshell/.last-wallpaper-path\"; " +
                         "  matugen image \"$wp\" -m " + mode + " --source-color-index 0; " +
                         "else " +
                         "  echo 'no wallpaper found' >&2; exit 2; " +
                         "fi"
            matugenApplyProc.command = ["bash", "-lc", cmdStr]
            matugenApplyProc.running = true
            themeWallpaperReadProc.running = true
        } else {
            root.themeWallpaperPath = ""
            var cmd = ["matugen", "color", "hex", preset.seed, "-m", (preset.mode || "dark")]
            if (preset.type) cmd = cmd.concat(["-t", preset.type])
            matugenApplyProc.command = cmd
            matugenApplyProc.running = true
        }
        saveColorPresets()
    }

    function saveColorPresets() {
        try {
            var json = JSON.stringify({ active: root.activeColorPreset, wallpaperMode: root.wallpaperColorMode }).replace(/'/g, "'\\''")
            var dir = root.configDir.replace(/'/g, "'\\''")
            var path = root.colorPresetsFile.replace(/'/g, "'\\''")
            colorPresetSaveProc.command = ["bash", "-lc", "mkdir -p '" + dir + "' && printf '%s' '" + json + "' > '" + path + "'"]
            colorPresetSaveProc.running = true
        } catch (e) {}
    }

    function presetSwatches(preset) {
        if (!preset) return []
        if (preset.palette)
            return [preset.palette.overlay || "#6c7086", preset.palette.accent2 || "#b4befe", preset.palette.accent || "#89b4fa"]
        if (preset.swatches && preset.swatches.length >= 3) return preset.swatches
        return [preset.seed || "#6c7086", preset.seed || "#b4befe", preset.seed || "#89b4fa"]
    }

    function colorPresetsByMode(m) {
        var out = []
        var list = root.colorPresets || []
        for (var i = 0; i < list.length; i++) {
            if ((list[i].mode || "dark") === m) out.push(list[i])
        }
        return out
    }
    function updatePlayer() {
        var players = Mpris.players ? Mpris.players.values : []
        var pinned = root.playerPopup ? root.playerPopup.pinnedId : ""
        var selection = PlayerSelection.choose(players, pinned, function(p) {
            return ((p.trackTitle && p.trackTitle !== "") || (p.trackArtist && p.trackArtist !== ""))
        })
        var chosen = selection.player
        root.player = chosen
        if (!chosen) {
            root.mediaTitle = ""; root.mediaArtist = ""; root.mediaArt = ""; root.mediaPlaying = false
            return
        }
        root.mediaTitle = chosen.trackTitle || ""
        root.mediaArtist = chosen.trackArtist || ""
        root.mediaArt = chosen.trackArtUrl || ""
        root.mediaPlaying = chosen.isPlaying === true
    }

    Component.onCompleted: {
        // Set the namespace after construction, before the first map (Quickshell #1411).
        root.WlrLayershell.namespace = "quickshell-controlcenter"
        updatePlayer()
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() { root.updatePlayer() }
    }
    Connections {
        target: root.playerPopup
        ignoreUnknownSignals: true
        function onPinnedIdChanged() { root.updatePlayer() }
        function onPlayerChanged() { root.updatePlayer() }
    }
    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onIsPlayingChanged() { root.updatePlayer() }
        function onPostTrackChanged() { root.updatePlayer() }
        function onTrackArtUrlChanged() { root.updatePlayer() }
    }
    Process {
        id: batteryProc
        command: ["bash", "-lc",
            "out=''; " +
            "def_sink=$(pactl get-default-sink 2>/dev/null || pactl info 2>/dev/null | awk -F': ' '/Default Sink:/{print $2; exit}'); " +
            "out=$(pactl list sinks 2>/dev/null | awk -v def=\"$def_sink\" ' " +
            "  $1==\"Sink\"{inb=0} " +
            "  $1==\"Name:\"{inb=1; sname=$2; desc=sname; pr=(sname==def?0:1)} " +
            "  inb && $1==\"Description:\"{sub(/^.*Description: /,\"\"); desc=$0} " +
            "  inb && index($0,\"battery\") && $0 ~ /%/{ " +
            "    line=$0; gsub(/^[ \\t]+/,\"\",line); " +
            "    if (match(line,/([0-9]{1,3})%/,m)) pct=m[1]; else pct=\"\"; " +
            "    sub(/:.*/,\"\",line); lbl=line; " +
            "    gsub(/bluetooth\\.battery\\.percentage|\\.percentage|\\.battery/,\"\",lbl); " +
            "    gsub(/[_\\.]+/,\" \",lbl); gsub(/^[ \\t]+|[ \\t]+$/,\"\",lbl); " +
            "    if (lbl==\"\") lbl=\"Battery\"; " +
            "    if (pct!=\"\") print pr \"\\t\" desc \"\\t\" lbl \"\\t\" pct; " +
            "  } " +
            "' | sort -n | cut -f2-); " +
            "if [ -n \"$out\" ]; then printf '%s\\n' \"$out\"; exit 0; fi; " +
            "if command -v headsetcontrol >/dev/null 2>&1; then " +
            "  hc=$(headsetcontrol -b 2>/dev/null || true); " +
            "  pct=$(printf '%s\\n' \"$hc\" | awk 'match($0,/([0-9]{1,3})%/,m){print m[1]; exit}'); " +
            "  if [ -n \"$pct\" ]; then printf '%s\\t%s\\t%s\\n' \"Headset\" \"\" \"$pct\"; exit 0; fi; " +
            "fi; " +
            "for dev in $(upower -e 2>/dev/null); do " +
            "  info=$(upower -i \"$dev\" 2>/dev/null) || continue; " +
            "  pct=$(printf '%s\\n' \"$info\" | awk '/^[[:space:]]*percentage:/{gsub(/%/,\"\",$2); print $2; exit}'); " +
            "  [ -z \"$pct\" ] && continue; " +
            "  model=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*model:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
            "  icon=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*icon-name:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
            "  np=$(printf '%s\\n' \"$info\" | awk -F: '/^[[:space:]]*native-path:/{sub(/^[^:]*:/,\"\",$0); gsub(/^[ \\t]+|[ \\t]+$/, \"\", $0); print $0; exit}'); " +
            "  low=$(printf '%s' \"$dev $model $icon $np\" | tr '[:upper:]' '[:lower:]'); " +
            "  case \"$low\" in *displaydevice*|*line_power*|*/ac*|*battery_bat*) continue ;; esac; " +
            "  case \"$low\" in *headset*|*headphone*|*earbud*|*airpod*|*buds*|*handsfree*|*audio-head*|*headset_dev*|*audio*) " +
            "      name=\"$model\"; [ -z \"$name\" ] && name=$(basename \"$dev\"); " +
            "      printf '%s\\t%s\\t%s\\n' \"$name\" \"\" \"${pct%.*}\" ;; esac; " +
            "done | awk -F'\\t' '!seen[$1\"\\t\"$3]++'"
        ]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = (this.text || "").trim().split("\n")
                var out = []
                for (var i = 0; i < lines.length; i++) {
                    var line = (lines[i] || "").trim()
                    if (line === "") continue
                    var parts = line.split("\t")
                    var name = (parts[0] || I18n.headphones).trim()
                    var label = ""
                    var pct = NaN
                    if (parts.length >= 3) { label = (parts[1] || "").trim(); pct = parseInt(parts[2]) }
                    else { pct = parseInt(parts[1]) }
                    if (isNaN(pct)) continue
                    var shownName = label && label !== "" && label.toLowerCase() !== "battery" ? name + " (" + label + ")" : name
                    out.push({ name: shownName, percent: pct })
                }
                root.headphoneBatteries = out
            }
        }
    }

    Process {
        id: netStatusProc
        command: ["bash", "-c",
            "nmcli -t -f TYPE,DEVICE,CONNECTION,STATE dev status | awk -F: '$4==\"connected\"{print $1\":\"$2\":\"$3; exit}'; " +
            "echo '---'; " +
            "nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | awk -F: '$1==\"*\"{print $2; exit}'; " +
            "echo '---'; " +
            "ip -4 -o addr show scope global 2>/dev/null | awk '{print $4; exit}'; " +
            "echo '---'; " +
            "nmcli -t -f WIFI g 2>/dev/null | head -n 1"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = this.text.split("---")
                var line = ((parts[0] || "").trim().split("\n")[0] || "").trim()
                var sigLine = ((parts[1] || "").trim().split("\n")[0] || "").trim()
                root.netIpAddr = ((parts[2] || "").trim().split("\n")[0] || "").trim()
                var wifiState = ((parts[3] || "").trim().split("\n")[0] || "").toLowerCase()
                if (wifiState.indexOf("disabled") !== -1 || wifiState === "off") root.netWifiEnabled = false
                else if (wifiState.indexOf("enabled") !== -1 || wifiState === "on") root.netWifiEnabled = true
                root.netSignal = (sigLine !== "" && !isNaN(parseInt(sigLine))) ? parseInt(sigLine) : -1

                if (line === "") {
                    root.netConnType = "none"; root.netDevice = ""; root.netSsid = ""; return
                }
                var p = line.split(":")
                var type = p[0] || ""
                root.netDevice = p[1] || ""
                if (type.indexOf("wifi") !== -1) { root.netConnType = "wifi"; root.netSsid = p[2] || "" }
                else if (type.indexOf("ethernet") !== -1) { root.netConnType = "ethernet"; root.netSsid = "" }
                else { root.netConnType = "other"; root.netSsid = p[2] || "" }
            }
        }
    }

    Process {
        id: netScanProc
        command: ["bash", "-c",
            "nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan auto 2>/dev/null | head -n 12; " +
            "echo '@@SAVED@@'; " +
            "nmcli -t -f NAME,TYPE con show 2>/dev/null | while IFS=: read -r name type; do " +
            "  [ \"$type\" = \"802-11-wireless\" ] || continue; " +
            "  ssid=$(nmcli con show id \"$name\" 2>/dev/null | awk -F: '/^802-11-wireless.ssid:/{sub(/^802-11-wireless.ssid: */,\"\",$0); print $0; exit}'); " +
            "  [ -n \"$ssid\" ] || ssid=\"$name\"; " +
            "  printf '%s\\t%s\\n' \"$ssid\" \"$name\"; " +
            "done"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.netScanning = false
                var chunks = (this.text || "").split("@@SAVED@@")
                var lines = (chunks[0] || "").split("\n")
                var savedMap = {}
                var savedLines = ((chunks[1] || "") + "").trim().split("\n")
                for (var s = 0; s < savedLines.length; s++) {
                    var sl = (savedLines[s] || "").trim()
                    if (sl === "") continue
                    var sp = sl.split("\t")
                    if ((sp[0] || "") !== "") savedMap[sp[0]] = sp[1] || sp[0]
                }
                var bySsid = {}
                var out = []
                for (var i = 0; i < lines.length; i++) {
                    var line = (lines[i] || "").trim()
                    if (line === "") continue
                    var parts = line.split(":")
                    var inUse = parts[0] === "*"
                    var ssid = parts[1] || ""
                    if (ssid === "") continue
                    var sig = parseInt(parts[2] || "0")
                    if (isNaN(sig)) sig = 0
                    var sec = parts.slice(3).join(":") || ""
                    var existing = bySsid[ssid]
                    if (existing) {
                        if (sig > existing.signal) existing.signal = sig
                        if (inUse) existing.inUse = true
                        continue
                    }
                    var savedName = savedMap[ssid]
                    var net = {
                        inUse: inUse, ssid: ssid, signal: sig, security: sec,
                        saved: savedName !== undefined, savedName: savedName || ssid
                    }
                    bySsid[ssid] = net
                    out.push(net)
                }
                out.sort(function(a, b) { if (a.inUse !== b.inUse) return a.inUse ? -1 : 1; return b.signal - a.signal })
                root.netWifiNetworks = out
            }
        }
    }

    Process {
        id: netActionProc
        property string kind: ""
        property string targetSsid: ""
        property bool fromDialog: false
        command: ["true"]
        running: false
        stdout: StdioCollector { id: netActionOut }
        stderr: StdioCollector { id: netActionErr }
        onExited: (code, status) => {
            var raw = (netActionErr.text || "") + "\n" + (netActionOut.text || "")
            root.finishNetAction(code, raw)
        }
    }
    Process { id: wifiToggleProc; command: ["bash", "-lc", "nmcli radio wifi on"]; running: false; onExited: root.refreshNetwork() }

    Process {
        id: settingsProc
        property string kind: ""
        command: ["true"]
        running: false
        stdout: StdioCollector { id: settingsOut }
        stderr: StdioCollector { id: settingsErr }
        onExited: (code, status) => {
            var kind = settingsProc.kind
            var outText = (settingsOut.text || "").trim()
            root.settingsBusy = false
            if (kind === "export") {
                if (code === 0 && outText !== "") {
                    if (root.themeTransfer) root.lastThemePath = outText
                    else root.lastBackupPath = outText
                    root.settingsStatusOk = true
                    root.settingsStatus = I18n.t("Экспорт сохранён: ", "Saved to: ") + outText
                } else {
                    root.settingsStatusOk = false
                    root.settingsStatus = I18n.t("Не удалось сохранить резервную копию", "Could not save backup")
                }
            } else if (kind === "import") {
                if (code === 0) {
                    colorPresetsView.reload()
                    Theme.reloadMatugenColors()
                    root.settingsDialogMode = ""
                    root.settingsDialogError = ""
                    keyHandler.focus = true
                    keyHandler.forceActiveFocus()
                    root.settingsStatusOk = true
                    root.settingsStatus = root.themeTransfer ? I18n.t("Оформление импортировано", "Theme imported") : I18n.t("Настройки импортированы", "Settings imported")
                } else {
                    root.settingsDialogError = root.settingsImportErrorText(code)
                }
            } else if (kind === "reset") {
                if (code === 0) {
                    colorPresetsView.reload()
                    Theme.reloadMatugenColors()
                    root.settingsDialogMode = ""
                    root.settingsDialogError = ""
                    keyHandler.focus = true
                    keyHandler.forceActiveFocus()
                    root.settingsStatusOk = true
                    root.settingsStatus = I18n.t("Настройки сброшены к значениям по умолчанию", "Default settings restored")
                } else {
                    root.settingsDialogError = root.settingsImportErrorText(code)
                    Qt.callLater(function() {
                        if (root.settingsDialogMode === "" || root.settingsBusy) return
                        if (root.settingsDialogMode === "import") importPathField.forceActiveFocus()
                        else { keyHandler.focus = true; keyHandler.forceActiveFocus() }
                    })
                }
            }
        }
    }

    Process {
        id: deviceInfoProc
        command: ["bash", "-c",
            "printf 'HOST\\t%s\\n' \"$(cat /etc/hostname 2>/dev/null || hostnamectl hostname 2>/dev/null || uname -n 2>/dev/null)\"; " +
            "os=$(grep -m1 '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | sed 's/^\"//;s/\"$//'); [ -z \"$os\" ] && os=\"$(uname -s 2>/dev/null)\"; printf 'OS\\t%s\\n' \"$os\"; " +
            "printf 'KERNEL\\t%s\\n' \"$(uname -sr 2>/dev/null)\"; " +
            "printf 'ARCH\\t%s\\n' \"$(uname -m 2>/dev/null)\"; " +
            "printf 'UPTIME\\t%s\\n' \"$(cut -d. -f1 /proc/uptime 2>/dev/null || echo 0)\"; " +
            "cpu=$(awk -F: '/^model name/{gsub(/^[ \\t]+/,\"\",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null); " +
            "[ -z \"$cpu\" ] && cpu=$(lscpu 2>/dev/null | awk -F: '/Model name/{gsub(/^[ \\t]+/,\"\",$2); print $2; exit}'); " +
            "[ -z \"$cpu\" ] && cpu=\"$(uname -p 2>/dev/null)\"; printf 'CPU\\t%s\\n' \"$cpu\"; " +
            "threads=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo 0); " +
            "cores=$(lscpu -p=CORE,SOCKET 2>/dev/null | grep -v '^#' | sort -u | wc -l 2>/dev/null); " +
            "case \"$cores\" in ''|0) cores=$threads ;; esac; " +
            "printf 'CPU_CORES\\t%s\\t%s\\n' \"$cores\" \"$threads\"; " +
            "awk '/^MemTotal:/{mt=$2} /^MemAvailable:/{ma=$2} /^SwapTotal:/{st=$2} /^SwapFree:/{sf=$2} END{mu=mt-ma; if(mu<0)mu=0; su=st-sf; if(su<0)su=0; pct=(mt>0?int(mu*100/mt):0); spct=(st>0?int(su*100/st):0); printf \"RAM\\t%d\\t%d\\t%d\\nSWAP\\t%d\\t%d\\t%d\\n\", mt, mu, pct, st, su, spct}' /proc/meminfo 2>/dev/null; " +
            "gpu=$(lspci 2>/dev/null | grep -Ei 'vga|3d|display' | sed 's/.*: //;s/ (rev[^)]*)//g' | awk '!seen[$0]++' | paste -sd '|' -); " +
            "printf 'GPU\\t%s\\n' \"$gpu\"; " +
            "df -Pk / 2>/dev/null | awk 'NR==2{gsub(/%/,\"\",$5); printf \"DISK\\t%s\\t%s\\t%s\\n\", $3, $2, $5}'"
        ]
        running: false
        onStarted: root.devInfoLoading = true
        stdout: StdioCollector {
            onStreamFinished: {
                root.devInfoLoading = false
                var lines = (this.text || "").split("\n")
                var gpus = []
                for (var i = 0; i < lines.length; i++) {
                    var line = (lines[i] || "").replace(/\r/g, "").trim()
                    if (line === "") continue
                    var p = line.split("\t")
                    var key = p[0] || ""
                    if (key === "HOST") root.devHost = p.slice(1).join("\t").trim()
                    else if (key === "OS") root.devOs = p.slice(1).join("\t").trim()
                    else if (key === "KERNEL") root.devKernel = p.slice(1).join("\t").trim()
                    else if (key === "ARCH") root.devArch = p.slice(1).join("\t").trim()
                    else if (key === "UPTIME") root.devUptimeSec = parseFloat(p[1] || "0") || 0
                    else if (key === "CPU") root.devCpu = p.slice(1).join("\t").trim()
                    else if (key === "CPU_CORES") { root.devCpuCores = parseInt(p[1] || "0") || 0; root.devCpuThreads = parseInt(p[2] || "0") || 0 }
                    else if (key === "RAM") { root.devRamTotalKb = parseFloat(p[1] || "0") || 0; root.devRamUsedKb = parseFloat(p[2] || "0") || 0; root.devRamPct = parseInt(p[3] || "0") || 0 }
                    else if (key === "SWAP") { root.devSwapTotalKb = parseFloat(p[1] || "0") || 0; root.devSwapUsedKb = parseFloat(p[2] || "0") || 0; root.devSwapPct = parseInt(p[3] || "0") || 0 }
                    else if (key === "GPU") {
                        var gv = p.slice(1).join("\t").trim()
                        if (gv !== "") gpus = gv.split("|").filter(function(x) { return (x || "").trim() !== "" })
                    }
                    else if (key === "DISK") { root.devDiskUsedKb = parseFloat(p[1] || "0") || 0; root.devDiskTotalKb = parseFloat(p[2] || "0") || 0; root.devDiskPct = parseInt(p[3] || "0") || 0 }
                }
                root.devGpus = gpus
            }
        }
        onExited: (code, status) => { root.devInfoLoading = false }
    }

    Process {
        id: devSensorsProc
        command: ["bash", "-lc", "command -v sensors >/dev/null 2>&1 && sensors -j 2>/dev/null || echo '{}'"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var txt = (this.text || "").trim()
                var temps = []
                root.devGpuEdgeTemp = -1
                root.devGpuPowerW = -1
                root.devGpuSclkMhz = -1
                root.devGpuMclkMhz = -1
                try {
                    var j = JSON.parse(txt || "{}")
                    for (var chip in j) {
                        if (!j.hasOwnProperty(chip)) continue
                        var obj = j[chip]
                        if (chip.indexOf("coretemp") === 0 || chip.indexOf("k10temp") === 0 || chip.indexOf("cpu") !== -1) {
                            for (var k in obj) {
                                if (!obj.hasOwnProperty(k) || k === "Adapter") continue
                                var v = obj[k]
                                if (v && typeof v === "object") {
                                    for (var sk in v) {
                                        if (sk.indexOf("temp") === 0 && sk.indexOf("_input") !== -1) {
                                            temps.push({ label: chip.indexOf("coretemp") === 0 ? "CPU " + k : k, value: Number(v[sk]), max: Number(v[sk.replace("_input", "_max")] || v[sk.replace("_input", "_crit")] || 100) })
                                        }
                                    }
                                }
                            }
                        }
                        if (chip.indexOf("amdgpu") === 0) {
                            for (var ak in obj) {
                                if (!obj.hasOwnProperty(ak) || ak === "Adapter") continue
                                var av = obj[ak]
                                if (ak === "edge" && av && av.temp1_input !== undefined) root.devGpuEdgeTemp = Number(av.temp1_input)
                                if (ak === "PPT" && av && av.power1_input !== undefined) root.devGpuPowerW = Number(av.power1_input)
                                if (ak === "sclk" && av && av.freq1_input !== undefined) root.devGpuSclkMhz = Number(av.freq1_input) / 1000000
                                if (ak === "mclk" && av && av.freq2_input !== undefined) root.devGpuMclkMhz = Number(av.freq2_input) / 1000000
                                if (av && typeof av === "object") {
                                    for (var ask in av) {
                                        if (ask.indexOf("temp") === 0 && ask.indexOf("_input") !== -1) {
                                            temps.push({ label: "GPU " + ak, value: Number(av[ask]), max: Number(av[ask.replace("_input", "_crit")] || 100) })
                                        }
                                    }
                                }
                            }
                        }
                    }
                } catch (e) {}
                temps.sort(function(a, b) { return (b.value || 0) - (a.value || 0) })
                root.devTemps = temps
            }
        }
    }

    Process {
        id: devUpdatesProc
        command: ["bash", "-lc", "if command -v pacman >/dev/null 2>&1; then c=$(pacman -Qu 2>/dev/null | wc -l); echo $c; elif command -v checkupdates >/dev/null 2>&1; then c=$(checkupdates 2>/dev/null | wc -l); echo $c; else echo -1; fi"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var v = parseInt((this.text || "").trim())
                root.devUpdatesCount = isNaN(v) ? -1 : v
            }
        }
    }

    function applyColorPresetsText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        try {
            var obj = JSON.parse(text)
            if (obj && obj.active) root.activeColorPreset = obj.active
            if (obj && obj.wallpaperMode) root.wallpaperColorMode = obj.wallpaperMode
            if (fromDefault) saveColorPresets()
            return true
        } catch (e) { return false }
    }

    function loadDefaultColorPresets() {
        if (defaultColorPresetsView.preload) defaultColorPresetsView.reload()
        else defaultColorPresetsView.preload = true
    }

    FileView {
        id: colorPresetsView
        path: root.colorPresetsFile
        preload: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            var txt = colorPresetsView.text()
            if (!root.applyColorPresetsText(txt, false)) {
                ConfigGuard.reportBroken("color-presets.json", txt)
                root.loadDefaultColorPresets()
            }
        }
        onLoadFailed: function(error) { root.loadDefaultColorPresets() }
    }

    FileView {
        id: defaultColorPresetsView
        path: root.defaultColorPresetsFile
        preload: false
        printErrors: false
        onLoaded: { root.applyColorPresetsText(defaultColorPresetsView.text(), true) }
    }

    Process {
        id: matugenApplyProc
        command: ["true"]
        running: false
        onStarted: { root.themeApplyBusy = true }
        onExited: (code, status) => {
            Theme.reloadMatugenColors()
            root.themeApplyBusy = false
            if (code === 0) {
                root.themeApplyStatus = "ok"
                root.themeApplyMessage = I18n.t("Применено: ", "Applied: ") + (root.themeApplyName || I18n.t("тема", "theme"))
            } else {
                root.themeApplyStatus = "error"
                var msg = I18n.t("Ошибка применения", "Could not apply")
                if (code === 2) msg = I18n.t("Обои не найдены (waypaper/config)", "Wallpaper not found (waypaper/config)")
                else msg = I18n.t("Ошибка применения (код ", "Could not apply (code ") + code + ")"
                root.themeApplyMessage = msg
            }
            themeStatusTimer.restart()
            themeWallpaperReadProc.running = true
        }
    }
    Process {
        id: themeWallpaperReadProc
        command: ["bash", "-lc", "cat \"$HOME/.config/quickshell/.last-wallpaper-path\" 2>/dev/null || true"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.themeWallpaperPath = (this.text || "").trim()
            }
        }
    }
    Timer {
        id: themeStatusTimer
        interval: 5000
        repeat: false
        onTriggered: { if (!root.themeApplyBusy) root.themeApplyStatus = "" }
    }
    Process { id: colorPresetSaveProc; command: ["bash", "-c", "true"]; running: false }

    Timer {
        interval: 15000
        running: root.visible && root.currentPage === "audio"
        repeat: true
        onTriggered: root.refreshBatteries()
    }
    Item {
        id: keyHandler
        anchors.fill: parent
        focus: true
        Keys.onPressed: (event) => {
            if (root.wifiDialogOpen) {
                if (event.key === Qt.Key_Escape) {
                    root.closeWifiDialog()
                    event.accepted = true
                }
                return
            }
            if (root.settingsDialogMode !== "") {
                if (event.key === Qt.Key_Escape) {
                    root.closeSettingsDialog()
                    event.accepted = true
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.confirmSettingsDialog()
                    event.accepted = true
                }
                return
            }
            if (root.notifScheduleDialogOpen) {
                if (event.key === Qt.Key_Escape) {
                    root.closeNotifScheduleDialog()
                    event.accepted = true
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.confirmNotifScheduleDialog()
                    event.accepted = true
                }
                return
            }
            if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                searchInput.forceActiveFocus()
                searchInput.selectAll()
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Escape) {
                root.visible = false
                event.accepted = true
                return
            }

            if (root.sectionTabs.length > 1 && (event.modifiers & Qt.ControlModifier)
                    && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                const tabs = root.sectionTabs
                const delta = event.modifiers & Qt.ShiftModifier ? -1 : 1
                const index = tabs.findIndex(p => p.id === root.currentPage)
                root.selectPage(tabs[(index + delta + tabs.length) % tabs.length].id)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier)) {
                root.moveSidebar(1)
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                root.moveSidebar(-1)
                event.accepted = true
                return
            }

            if (root.navZone === "sidebar") {
                if (root.sectionTabs.length && (event.key === Qt.Key_Left ||
                        (event.key === Qt.Key_Right && !root.expanded[root.sectionId]))) {
                    root.setExpanded(root.sectionId, event.key === Qt.Key_Right)
                    event.accepted = true
                    return
                }
                if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                    root.moveSidebar(-1); event.accepted = true
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                    root.moveSidebar(1); event.accepted = true
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space || event.key === Qt.Key_L) {
                    root.contentFocusIndex = 0
                    root.navZone = "content"
                    event.accepted = true
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                    event.accepted = true
                }
                return
            }

            var count = root.contentCount(root.currentPage)
            if (count <= 0) {
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { root.navZone = "sidebar"; event.accepted = true }
                return
            }

            var idx = root.contentFocusIndex
            function clampIdx(i) { return Math.max(0, Math.min(count - 1, i)) }

            if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                if (root.currentPage === "dock" && idx < 5) idx = (idx + 4) % 5
                else if (root.currentPage === "dock") idx = idx - 1
                else if (root.currentPage === "network" && idx === 1) idx = 0
                else if (root.currentPage === "bar" && idx > 0) idx = idx - 1
                else if (root.currentPage === "colors" && idx === 1) idx = 0
                else if (root.currentPage === "colors" && idx === 2) idx = 1
                else if (root.currentPage === "colors" && idx >= 3) {
                    var dc = root.colorPresetsByMode("dark").length
                    var ci = idx - 3
                    if (ci < dc) { if (ci % 2 === 1) idx = idx - 1; else { root.navZone = "sidebar"; event.accepted = true; return } }
                    else { var li = ci - dc; if (li % 2 === 1) idx = idx - 1; else { root.navZone = "sidebar"; event.accepted = true; return } }
                } else if (root.currentPage === "general") {
                    var gqL = root.generalQuickColumns()
                    var gsL = root.generalSettingsColumns()
                    if (idx <= 1 || idx === 11) { root.navZone = "sidebar"; event.accepted = true; return }
                    else if (idx <= 7) {
                        if ((idx - 2) % gqL === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                        idx = idx - 1
                    } else {
                        if ((idx - 8) % gsL === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                        idx = idx - 1
                    }
                } else if (root.currentPage === "audio") {
                    if (idx === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                    else if (idx >= 1 && idx <= 1) idx = 0
                    else if (idx > 1) idx = idx - 1
                } else if (root.currentPage === "notifications") {
                    if (idx >= 1 && idx <= 3) idx = idx - 1
                    else if (idx >= 6) idx = idx - 1
                    else { root.navZone = "sidebar"; event.accepted = true; return }
                }
                else { root.navZone = "sidebar"; event.accepted = true; return }
                root.contentFocusIndex = clampIdx(idx)
                event.accepted = true
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                if (root.currentPage === "dock" && idx < 5) idx = (idx + 1) % 5
                else if (root.currentPage === "dock") idx = clampIdx(idx + 1)
                else if (root.currentPage === "bar" && idx < 3) idx = idx + 1
                else if (root.currentPage === "colors" && idx >= 0 && idx < 2) idx = idx + 1
                else if (root.currentPage === "colors" && idx >= 3) {
                    var dc2 = root.colorPresetsByMode("dark").length
                    var lc2 = root.colorPresetsByMode("light").length
                    var ci2 = idx - 3
                    if (ci2 < dc2) { if (ci2 % 2 === 0 && ci2 + 1 < dc2) idx = idx + 1 }
                    else { var li2 = ci2 - dc2; if (li2 % 2 === 0 && li2 + 1 < lc2) idx = idx + 1 }
                } else if (root.currentPage === "general") {
                    var gqR = root.generalQuickColumns()
                    var gsR = root.generalSettingsColumns()
                    if (idx === 0) idx = 1
                    else if (idx === 1) idx = count > 2 ? 2 : 1
                    else if (idx <= 7) {
                        if ((idx - 2) % gqR !== gqR - 1 && idx < 7) idx = idx + 1
                    } else {
                        if ((idx - 8) % gsR !== gsR - 1 && idx + 1 < 11) idx = idx + 1
                    }
                } else if (root.currentPage === "audio") {
                    idx = clampIdx(idx + 1)
                } else if (root.currentPage === "notifications") {
                    if (idx < 3) idx = idx + 1
                    else if (idx === 4 && count > 5) idx = 5
                    else if (idx >= 5) idx = clampIdx(idx + 1)
                }
                else idx = clampIdx(idx + 1)
                root.contentFocusIndex = clampIdx(idx)
                event.accepted = true
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                if (root.currentPage === "dock") {
                    if (idx === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                    if (idx <= 4) idx = 0
                    else idx = 4
                } else if (root.currentPage === "bar") {
                    root.navZone = "sidebar"
                    event.accepted = true
                    return
                } else if (root.currentPage === "colors") {
                    var dc3 = root.colorPresetsByMode("dark").length
                    if (idx <= 0) { root.navZone = "sidebar"; event.accepted = true; return }
                    else if (idx <= 2) idx = 0
                    else {
                        var ci3 = idx - 3
                        if (ci3 < dc3) {
                            if (ci3 < 2) idx = 1
                            else idx = idx - 2
                        } else {
                            var li3 = ci3 - dc3
                            if (li3 < 2) idx = 3 + Math.max(0, dc3 - 2 + (li3 % 2))
                            else idx = idx - 2
                        }
                    }
                } else if (root.currentPage === "general") {
                    var gqU = root.generalQuickColumns()
                    var gsU = root.generalSettingsColumns()
                    if (idx === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                    else if (idx === 1) idx = 0
                    else if (idx === 11) idx = 8 + Math.floor(2 / gsU) * gsU
                    else if (idx <= 7) {
                        var qiU = idx - 2
                        if (qiU < gqU) idx = 1
                        else idx = 2 + (qiU % gqU)
                    } else {
                        var siU = idx - 8
                        if (siU >= gsU) { root.contentFocusIndex = clampIdx(idx - gsU); event.accepted = true; return }
                        var quickLastRow = 2 + Math.floor(5 / gqU) * gqU
                        idx = Math.min(7, quickLastRow + Math.min(siU % gsU, gqU - 1))
                    }
                } else if (root.currentPage === "network") {
                    if (idx === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                    else if (idx <= 2) idx = 0
                    else idx = idx - 1
                } else if (root.currentPage === "notifications") {
                    if (idx === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                    else idx = idx - 1
                } else if (root.currentPage === "audio") {
                    if (idx === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                    else idx = idx - 1
                } else {
                    if (idx === 0) { root.navZone = "sidebar"; event.accepted = true; return }
                    idx = idx - 1
                }
                root.contentFocusIndex = clampIdx(idx)
                event.accepted = true
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                if (root.currentPage === "dock") {
                    if (idx < 4) idx = idx + 1
                    else if (idx === 4) idx = count > 5 ? 5 : 4
                    else idx = clampIdx(idx + 1)
                } else if (root.currentPage === "bar") {
                    idx = clampIdx(idx + 1)
                } else if (root.currentPage === "colors") {
                    var dc4 = root.colorPresetsByMode("dark").length
                    var lc4 = root.colorPresetsByMode("light").length
                    if (idx === 0) idx = 1
                    else if (idx <= 2) idx = 3
                    else {
                        var ci4 = idx - 3
                        if (ci4 < dc4) {
                            if (ci4 + 2 < dc4) idx = idx + 2
                            else if (lc4 > 0) idx = 3 + dc4 + Math.min(ci4 % 2, lc4 - 1)
                            else idx = idx
                        } else {
                            var li4 = ci4 - dc4
                            if (li4 + 2 < lc4) idx = idx + 2
                        }
                    }
                } else if (root.currentPage === "general") {
                    var gqD = root.generalQuickColumns()
                    var gsD = root.generalSettingsColumns()
                    if (idx === 0) idx = 1
                    else if (idx === 1) idx = count > 2 ? 2 : 1
                    else if (idx <= 7) {
                        var qiD = idx - 2
                        var nextQ = qiD + gqD
                        if (nextQ <= 5) idx = 2 + nextQ
                        else if (count > 8) {
                            var qCol = qiD % gqD
                            idx = 8 + Math.min(qCol, Math.min(gsD, 3) - 1)
                        }
                    } else if (idx < 11) {
                        idx = idx + gsD < 11 ? idx + gsD : 11
                    }
                } else if (root.currentPage === "network") {
                    idx = clampIdx(idx + 1)
                } else {
                    idx = clampIdx(idx + 1)
                }
                root.contentFocusIndex = clampIdx(idx)
                event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.activateFocused()
                event.accepted = true
            } else if (event.key === Qt.Key_Home) {
                root.contentFocusIndex = 0
                event.accepted = true
            } else if (event.key === Qt.Key_End) {
                root.contentFocusIndex = count - 1
                event.accepted = true
            }
        }
    }

    property real panelOffsetX: 0
    property real panelOffsetY: 0

    MouseArea { anchors.fill: parent; onClicked: root.visible = false }

    GlassSurface {
        id: panel
        readingSurface: true
        compositorGlass: root.useGlassLayer
        x: Math.round((parent.width - width) / 2 + root.panelOffsetX)
        y: Math.round((parent.height - height) / 2 + root.panelOffsetY)
        width: Math.min(860, parent.width - 40)
        height: Math.min(640, parent.height - 40,
                         Math.max(contentRow.implicitHeight, root.sidebarMinHeight - 24) + 24)
        radius: 20
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        opacity: root.visible ? 1 : 0
        scale: Theme.reducedMotion ? 1 : (root.visible ? 1 : 0.97)
        animateColor: true
        sheen: true
        sheenActive: root.visible
        sheenDuration: 8000
        sheenPause: 4500
        sheenOpacity: 0.55

        Behavior on opacity { NumberAnimation { duration: Theme.motionDuration(160) } }
        Behavior on scale { enabled: !Theme.reducedMotion && Theme.sheenEnabled && root.visible; SpringAnimation { spring: 4; damping: 0.35; epsilon: 0.0005 } }

        MouseArea { anchors.fill: parent; onClicked: {} }

        MouseArea {
            id: panelDragArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 28
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real pressX: 0
            property real pressY: 0
            onPressed: (mouse) => { pressX = mouse.x; pressY = mouse.y }
            onPositionChanged: (mouse) => {
                if (!pressed) return
                root.panelOffsetX += mouse.x - pressX
                root.panelOffsetY += mouse.y - pressY
                var maxX = Math.max(0, (root.width - panel.width) / 2)
                var maxY = Math.max(0, (root.height - panel.height) / 2)
                root.panelOffsetX = Math.max(-maxX, Math.min(maxX, root.panelOffsetX))
                root.panelOffsetY = Math.max(-maxY, Math.min(maxY, root.panelOffsetY))
            }
            onDoubleClicked: { root.panelOffsetX = 0; root.panelOffsetY = 0 }
            z: 2
        }

        RowLayout {
            id: contentRow
            anchors.fill: parent
            anchors.margins: 12
            spacing: 12
            Rectangle {
                id: sidebarRect
                Layout.preferredWidth: 190
                Layout.fillHeight: true
                radius: 14
                color: root.useGlassLayer ? root.groupFill : Theme.glassCard
                border.color: Theme.glassBorder
                border.width: Theme.glassEnabled ? 1 : 0
                // Высоту панели задаёт контент страницы или sidebarMinHeight;
                // сам список навигации при нехватке места скроллится.
                implicitHeight: 0

                Column {
                    id: sidebarCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 6

                    Text {
                        id: sideTitle
                        width: parent.width
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 10
                        text: I18n.t("Центр управления", "Control Center")
                        color: root.labelInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round((13) * FontConfig.scale)
                        font.bold: true
                        leftPadding: 6
                        topPadding: 4
                        bottomPadding: 4
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.glassEnabled ? Theme.glassBorder : Theme.surface1 }

                    // Поиск по настройкам: фильтрует индекс и открывает нужную страницу.
                    Rectangle {
                        id: searchBox
                        width: parent.width
                        height: 34
                        radius: 10
                        color: searchInput.activeFocus ? Theme.chipFillHover : Theme.chipFill
                        border.color: searchInput.activeFocus ? Theme.accent : (Theme.glassEnabled ? Theme.glassBorder : Theme.chipFillHover)
                        border.width: searchInput.activeFocus ? 2 : 1
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "󰍉"
                                color: searchInput.activeFocus ? Theme.accent : root.detailInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((13) * FontConfig.scale)
                            }

                            TextInput {
                                id: searchInput
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 46
                                color: root.labelInk
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.accentInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((11) * FontConfig.scale)
                                clip: true
                                selectByMouse: true
                                onTextEdited: root.searchQuery = text
                                onActiveFocusChanged: root.searchFocused = activeFocus
                                Keys.onPressed: (event) => {
                                    if (event.key === Qt.Key_Escape) {
                                        if (text !== "") { text = ""; root.searchQuery = "" }
                                        else searchInput.focus = false
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_Down && root.searchResults.length > 0) {
                                        root.searchCursor = (root.searchCursor + 1) % root.searchResults.length
                                        navFlick.ensureSearchVisible()
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_Up && root.searchResults.length > 0) {
                                        root.searchCursor = (root.searchCursor - 1 + root.searchResults.length) % root.searchResults.length
                                        navFlick.ensureSearchVisible()
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        if (root.searchResults.length > 0)
                                            root.gotoSearchResult(root.searchResults[root.searchCursor].page)
                                        event.accepted = true
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: searchInput.text === ""
                                    text: I18n.t("Поиск настроек", "Search settings")
                                    color: root.detailInk
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: searchInput.text !== ""
                                text: "󰅖"
                                color: clearSearchArea.containsMouse ? Theme.red : root.detailInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((12) * FontConfig.scale)
                                MouseArea {
                                    id: clearSearchArea
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { searchInput.text = ""; root.searchQuery = "" }
                                }
                            }
                        }
                    }

                    Flickable {
                        id: navFlick
                        width: parent.width
                        height: Math.max(0, parent.height - y - 8 - sidebarCol.spacing)
                        clip: true
                        contentWidth: width
                        contentHeight: root.searchQuery === "" ? navCol.implicitHeight : searchCol.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds

                        // Держим активную кнопку навигации в зоне видимости
                        // (переключение страниц с клавиатуры).
                        property string revealingGroup: ""
                        Timer {
                            id: revealTimeout
                            interval: 250
                            onTriggered: navFlick.revealingGroup = ""
                        }
                        onContentHeightChanged: {
                            if (revealingGroup && root.searchQuery === "")
                                ensureActiveVisible(revealingGroup)
                        }
                        onMovementStarted: revealingGroup = ""
                        function ensureActiveVisible(groupId) {
                            if (root.searchQuery !== "") return
                            let top = 0
                            for (let i = 0; i < navRows.count; ++i) {
                                const item = navRows.itemAt(i)
                                if (!item) continue
                                const row = item.modelData
                                const target = groupId ? row.group && row.id === groupId
                                    : row.group ? row.id === root.sectionId && !root.expanded[row.id]
                                    : row.id === root.currentPage
                                if (target) {
                                    let bottom = top + item.height
                                    if (groupId) {
                                        for (let j = i + 1; j < navRows.count; ++j) {
                                            const child = navRows.itemAt(j)
                                            if (!child || child.modelData.parentId !== groupId) break
                                            bottom += child.height
                                        }
                                    }
                                    if (top < contentY) contentY = top
                                    else if (bottom > contentY + height) contentY = Math.min(top, bottom - height)
                                    return
                                }
                                top += item.height
                            }
                        }
                        Connections {
                            target: root
                            function onCurrentPageChanged() { Qt.callLater(navFlick.ensureActiveVisible) }
                            function onSearchQueryChanged() {
                                navFlick.revealingGroup = ""
                                navFlick.contentY = 0
                                if (root.searchQuery === "") Qt.callLater(navFlick.ensureActiveVisible)
                            }
                        }

                        function ensureSearchVisible() {
                            var top = searchCol.children[0].height + searchCol.spacing + root.searchCursor * (44 + searchCol.spacing)
                            if (top < navFlick.contentY) navFlick.contentY = top
                            else if (top + 44 > navFlick.contentY + navFlick.height)
                                navFlick.contentY = top + 44 - navFlick.height
                        }

                        Column {
                            id: navCol
                            width: parent.width
                            spacing: 0
                            visible: root.searchQuery === ""

                            Repeater {
                                id: navRows
                                model: root.menuRows
                                delegate: Item {
                                    id: menuRow
                                    required property var modelData
                                    readonly property bool expanded: !!root.expanded[modelData.id]
                                    readonly property bool active: modelData.group
                                        ? !expanded && root.sectionId === modelData.id
                                        : root.currentPage === modelData.id
                                    width: navCol.width
                                    readonly property bool childRow: !!modelData.parentId
                                    readonly property bool open: childRow ? !!root.expanded[modelData.parentId] : expanded
                                    property real progress: open ? 1 : 0
                                    Behavior on progress {
                                        enabled: root.visible && !Theme.reducedMotion && Theme.sheenEnabled && navCol.visible
                                        NumberAnimation {
                                            duration: Theme.motionDuration(menuRow.open ? 210 : 160)
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                    height: childRow ? Math.round(root.menuHeight * progress) : root.menuHeight
                                    visible: height > 0
                                    clip: childRow && progress < 1
                                    opacity: childRow ? progress : 1
                                    enabled: !childRow || (open && progress > 0.9)
                                    Accessible.role: Accessible.Button
                                    Accessible.name: modelData.title
                                    Accessible.selected: active
                                    Accessible.onPressAction: activate()
                                    function activate() {
                                        if (modelData.group) root.setExpanded(modelData.id, !expanded)
                                        else root.selectPage(modelData.id)
                                    }

                                    Rectangle {
                                        // Keep glyphs at full size while the row unfolds.
                                        x: menuRow.childRow ? 17 : 0
                                        y: 1 + (menuRow.height - root.menuHeight) * 0.5
                                        width: parent.width - x
                                        height: root.menuHeight - 2
                                        radius: Theme.materialActive ? height / 2 : 10
                                        color: menuRow.active ? (Theme.materialActive ? Theme.primaryContainer
                                            : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22))
                                            : sideMouse.containsMouse ? Theme.chipFillHover : "transparent"
                                        Behavior on color { ColorAnimation { duration: Theme.motionDuration(130) } }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 10
                                            Text {
                                                Layout.preferredWidth: 18
                                                horizontalAlignment: Text.AlignHCenter
                                                text: menuRow.modelData.icon
                                                color: menuRow.active ? (Theme.materialActive ? Theme.containerInk : Theme.accent) : root.labelInk
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round(16 * FontConfig.scale)
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: menuRow.modelData.title
                                                color: menuRow.active && Theme.materialActive ? Theme.containerInk : menuRow.active || sideMouse.containsMouse ? root.labelInk : root.detailInk
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round(12 * FontConfig.scale)
                                                font.bold: menuRow.active
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                visible: !!menuRow.modelData.group
                                                text: ""
                                                rotation: 180 * menuRow.progress
                                                color: root.labelInk
                                                font.family: FontConfig.family
                                                font.pixelSize: 16
                                            }
                                        }
                                        MouseArea {
                                            id: sideMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: menuRow.activate()
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            id: searchCol
                            width: parent.width
                            spacing: 6
                            visible: root.searchQuery !== ""

                            Rectangle {
                                width: parent.width
                                height: 30
                                radius: 8
                                color: "transparent"
                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.searchResults.length === 0
                                        ? I18n.t("Ничего не найдено", "No results")
                                        : (I18n.t("Найдено: ", "Results: ") + root.searchResults.length)
                                    color: root.detailInk
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((10) * FontConfig.scale)
                                }
                            }

                            Repeater {
                                model: root.searchResults
                                delegate: Rectangle {
                                    id: searchItem
                                    required property var modelData
                                    required property int index
                                    width: parent.width
                                    height: 44
                                    radius: 10
                                    readonly property bool selected: index === root.searchCursor
                                    readonly property bool hov: searchMouse.containsMouse
                                    color: (selected || hov) ? Theme.emphasis(false, false, hov) : Theme.chipFill
                                    border.color: selected ? Theme.accent : (Theme.glassEnabled ? Theme.glassBorder : Theme.surface1)
                                    border.width: selected ? 2 : 1
                                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                    Column {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 1

                                        Text {
                                            width: parent.width
                                            text: searchItem.modelData.label
                                            color: (searchItem.selected || searchItem.hov) ? Theme.accentInk : root.labelInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((11) * FontConfig.scale)
                                            font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: parent.width
                                            text: root.labelForPage(searchItem.modelData.page)
                                            color: (searchItem.selected || searchItem.hov) ? Theme.accentInk : root.detailInk
                                            font.family: FontConfig.family
                                            font.pixelSize: Math.round((9) * FontConfig.scale)
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: searchMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: root.searchCursor = searchItem.index
                                        onClicked: root.gotoSearchResult(searchItem.modelData.page)
                                    }
                                }
                            }
                        }
                    }

                    Item { width: 1; height: 8 }
                }
            }
            Rectangle {
                id: contentRect
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: "transparent"
                implicitHeight: contentCol.implicitHeight

                Column {
                    id: contentCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    // Симметричные внутренние отступы контента: слева и справа
                    // одинаковый зазор от краёв контентной зоны.
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 12

                    RowLayout {
                        id: headerRow
                        // Keep the header (including the close button) above
                        // the drag strip, which otherwise swallows its clicks.
                        z: 3
                        width: parent.width
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: root.currentEntry.label
                            elide: Text.ElideRight
                            color: root.labelInk
                            font.family: FontConfig.family
                            font.pixelSize: Math.round((17) * FontConfig.scale)
                            font.bold: true
                        }

                        CCSectionTabs {
                            Layout.preferredWidth: Math.round(92 * FontConfig.scale)
                            Accessible.name: I18n.t("Язык интерфейса", "Interface language")
                            tabs: [{ id: "ru", label: "RU" }, { id: "en", label: "EN" }]
                            current: I18n.language
                            onSelected: id => I18n.select(id)
                        }

                        Rectangle {
                            width: 28; height: 28; radius: 8
                            color: closeArea.containsMouse
                                ? (Theme.glassEnabled ? Theme.glassTint(Theme.red, 0.52) : Theme.red)
                                : Theme.chipFill
                            border.color: Theme.glassEnabled ? Theme.glassBorder : "transparent"
                            border.width: Theme.glassEnabled ? 1 : 0
                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                            Text {
                                anchors.centerIn: parent
                                text: "󰅖"
                                color: closeArea.containsMouse ? Theme.accentInk : root.detailInk
                                font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                            MouseArea {
                                id: closeArea
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.visible = false
                            }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.glassEnabled ? Theme.glassBorder : Theme.surface }

                    Item {
                        width: parent.width
                        height: quickGrid.implicitHeight

                        CCTileGrid {
                            id: quickGrid
                            anchors.top: parent.top
                            width: parent.width
                            minTileWidth: 96
                            tileHeight: 56
                            spacing: 12
                            maxColumns: 6
                            model: ["wifi", "bt", "dnd", "mic", "profile"]
                            tileDelegate: CCTile {
                                required property string modelData
                                Layout.preferredWidth: quickGrid.tileWidth
                                Layout.preferredHeight: quickGrid.tileHeight
                                width: quickGrid.tileWidth
                                height: quickGrid.tileHeight
                                icon: {
                                    if (modelData === "wifi") return root.netWifiEnabled ? "󰖩" : "󰖪"
                                    if (modelData === "bt") return BluetoothService.powered ? "󰂯" : "󰂲"
                                    if (modelData === "dnd") return NotificationService.dnd ? "󰂛" : "󰂚"
                                    if (modelData === "mic") return (root.sourceAudio && root.sourceAudio.muted) ? "󰍭" : "󰍬"
                                    return PowerProfileService.available ? PowerProfileService.iconFor(PowerProfileService.current) : "󰾅"
                                }
                                text: {
                                    if (modelData === "wifi") return "Wi-Fi"
                                    if (modelData === "bt") return "BT"
                                    if (modelData === "dnd") return "DND"
                                    if (modelData === "mic") return I18n.t("Мик", "Mic")
                                    if (!PowerProfileService.available) return I18n.t("Питание", "Power")
                                    return PowerProfileService.current === "performance" ? I18n.t("Произв.", "Perf.") : (PowerProfileService.current === "power-saver" ? I18n.t("Эконом.", "Saver") : I18n.t("Баланс", "Balanced"))
                                }
                                active: {
                                    if (modelData === "wifi") return root.netWifiEnabled
                                    if (modelData === "bt") return BluetoothService.powered
                                    if (modelData === "dnd") return NotificationService.dnd
                                    if (modelData === "mic") return !(root.sourceAudio && root.sourceAudio.muted)
                                    return PowerProfileService.available && PowerProfileService.current === "performance"
                                }
                                onClicked: {
                                    if (modelData === "wifi") root.toggleWifiRadio()
                                    else if (modelData === "bt") BluetoothService.togglePower()
                                    else if (modelData === "dnd") NotificationService.toggleDnd()
                                    else if (modelData === "mic") Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_SOURCE@", "toggle"])
                                    else {
                                        if (!PowerProfileService.available) { root.selectPage("power"); return }
                                        var ps = PowerProfileService.profiles && PowerProfileService.profiles.length > 0 ? PowerProfileService.profiles : ["power-saver", "balanced", "performance"]
                                        var idx = ps.indexOf(PowerProfileService.current)
                                        PowerProfileService.setProfile(ps[(idx + 1) % ps.length])
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        id: pageArea
                        width: parent.width
                        height: root.pageAreaHeight
                        // Страницы не вылезают за пределы контентной зоны
                        // при переходах.
                        clip: true
                        // Плавное изменение высоты при смене страницы и
                        // изменении контента.
                        Behavior on height { NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                        Loader {
                            id: netLoader
                            anchors.fill: parent
                            active: root.loadedPages["network"] === true
                            source: "controlcenter/CCNetworkPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: audioLoader
                            anchors.fill: parent
                            active: root.loadedPages["audio"] === true
                            source: "controlcenter/CCAudioPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: displayLoader
                            anchors.fill: parent
                            active: root.loadedPages["display"] === true
                            source: "controlcenter/CCDisplayPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: notifLoader
                            anchors.fill: parent
                            active: root.loadedPages["notifications"] === true
                            source: "controlcenter/CCNotificationsPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: btLoader
                            anchors.fill: parent
                            active: root.loadedPages["bluetooth"] === true
                            source: "controlcenter/CCBluetoothPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: barLoader
                            anchors.fill: parent
                            active: root.loadedPages["bar"] === true
                            source: "controlcenter/CCBarPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: dockLoader
                            anchors.fill: parent
                            active: root.loadedPages["dock"] === true
                            source: "controlcenter/CCDockPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: widgetsLoader
                            anchors.fill: parent
                            active: root.loadedPages["widgets"] === true
                            source: "controlcenter/CCWidgetsPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: colorsLoader
                            anchors.fill: parent
                            active: root.loadedPages["colors"] === true
                            source: "controlcenter/CCColorsPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: fontsLoader
                            anchors.fill: parent
                            active: root.loadedPages["fonts"] === true
                            source: "controlcenter/CCFontsPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: updatesLoader
                            anchors.fill: parent
                            active: root.loadedPages["updates"] === true
                            source: "controlcenter/CCUpdatesPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: powerLoader
                            anchors.fill: parent
                            active: root.loadedPages["power"] === true
                            source: "controlcenter/CCPowerPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                        Loader {
                            id: generalLoader
                            anchors.fill: parent
                            active: root.loadedPages["general"] === true
                            source: "controlcenter/CCGeneralPage.qml"
                            onLoaded: if (item && item.hasOwnProperty("cc")) item.cc = root
                        }
                    }

                    Text {
                        id: escHint
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: (root.sectionTabs.length > 1 ? I18n.t("Ctrl+Tab — сменить подпункт     ", "Ctrl+Tab — next item     ") : "") + I18n.t("Esc — закрыть", "Esc — close")
                        color: root.detailInk
                        font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                }
            }
        }

        Item {
            id: wifiDialogOverlay
            anchors.fill: parent
            z: 10
            visible: root.wifiDialogOpen

            onVisibleChanged: {
                if (visible) {
                    hiddenSsidField.text = root.wifiDialogMode === "hidden" ? root.wifiDialogSsid : ""
                    passwordField.text = ""
                    Qt.callLater(function() {
                        if (!root.wifiDialogOpen) return
                        if (root.wifiDialogMode === "hidden") hiddenSsidField.forceActiveFocus()
                        else passwordField.forceActiveFocus()
                    })
                } else {
                    passwordField.text = ""
                    hiddenSsidField.text = ""
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.closeWifiDialog()
            }

            GlassSurface {
                id: wifiDialogCard
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 48)
                height: dialogCol.implicitHeight + 32
                radius: 16
                base: Theme.glassPanelStrong
                edge: Theme.glassBorderStrong
                borderWidth: 1
                highlight: true

                MouseArea { anchors.fill: parent; onClicked: {} }

                Column {
                    id: dialogCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 10

                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Text {
                            text: root.wifiDialogMode === "hidden" ? "󰖩" : "󰤨"
                            color: Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                        Text {
                            Layout.fillWidth: true
                            text: root.wifiDialogMode === "hidden" ? I18n.t("Скрытая сеть", "Hidden network") : I18n.t("Подключение к сети", "Join network")
                            color: Theme.fg
                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true
                        }
                    }

                    Text {
                        width: parent.width
                        visible: root.wifiDialogMode !== "hidden"
                        text: root.wifiDialogSsid
                        color: Theme.accent2
                        font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale); font.bold: true
                        elide: Text.ElideRight
                    }

                    Column {
                        width: parent.width
                        spacing: 4
                        visible: root.wifiDialogMode === "hidden"
                        Text {
                            text: I18n.t("Имя сети (SSID)", "Network name (SSID)")
                            color: Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        Rectangle {
                            width: parent.width
                            height: 38
                            radius: 10
                            color: Theme.chipFill
                            border.color: hiddenSsidField.activeFocus ? Theme.accent : Theme.chipFillHover
                            border.width: hiddenSsidField.activeFocus ? 2 : 1
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                            TextField {
                                id: hiddenSsidField
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                enabled: !root.wifiDialogBusy
                                placeholderText: I18n.t("Например, HomeWiFi", "e.g. HomeWiFi")
                                placeholderTextColor: Theme.fgMuted
                                color: Theme.fg
                                font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                background: null
                                selectByMouse: true
                                onTextEdited: root.wifiDialogSsid = text
                                onAccepted: root.submitWifiDialog()
                                Keys.onPressed: (event) => {
                                    if (event.key === Qt.Key_Escape) { root.closeWifiDialog(); event.accepted = true }
                                }
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        spacing: 4
                        Text {
                            text: root.wifiDialogMode === "hidden" ? I18n.t("Пароль (если требуется)", "Password (if required)") : I18n.t("Пароль", "Password")
                            color: Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        Rectangle {
                            width: parent.width
                            height: 38
                            radius: 10
                            color: Theme.chipFill
                            border.color: passwordField.activeFocus ? Theme.accent : Theme.chipFillHover
                            border.width: passwordField.activeFocus ? 2 : 1
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                            TextField {
                                id: passwordField
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                enabled: !root.wifiDialogBusy
                                echoMode: TextInput.Password
                                placeholderText: root.wifiDialogMode === "hidden" ? I18n.t("Необязательно", "Optional") : I18n.t("Введите пароль", "Enter the password")
                                placeholderTextColor: Theme.fgMuted
                                color: Theme.fg
                                font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                background: null
                                selectByMouse: true
                                onTextEdited: root.wifiDialogPassword = text
                                onAccepted: root.submitWifiDialog()
                                Keys.onPressed: (event) => {
                                    if (event.key === Qt.Key_Escape) { root.closeWifiDialog(); event.accepted = true }
                                }
                            }
                        }
                    }

                    StatusMessage {
                        width: parent.width
                        visible: root.wifiDialogError !== ""
                        kind: "error"
                        compact: true
                        centered: false
                        title: root.wifiDialogError
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            visible: root.wifiDialogBusy
                            text: I18n.t("󰑓 Подключение…", "󰑓 Connecting…")
                            color: Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                        Rectangle {
                            id: cancelNetBtn
                            Layout.preferredWidth: 86
                            Layout.preferredHeight: 34
                            radius: 10
                            color: (cancelNetMouse.containsMouse && !root.wifiDialogBusy) ? Theme.chipFillHover : Theme.chipFill
                            border.color: Theme.chipFillHover; border.width: 1
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                            Text {
                                anchors.centerIn: parent
                                text: I18n.t("Отмена", "Cancel")
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                            MouseArea {
                                id: cancelNetMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !root.wifiDialogBusy
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.closeWifiDialog()
                            }
                        }
                        Rectangle {
                            id: submitNetBtn
                            Layout.preferredWidth: 112
                            Layout.preferredHeight: 34
                            radius: 10
                            color: root.wifiDialogBusy ? Theme.chipFillHover : Theme.accentButton(submitNetMouse.containsMouse)
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                            Text {
                                anchors.centerIn: parent
                                text: root.wifiDialogBusy ? I18n.t("Подключение…", "Connecting…") : I18n.t("Подключиться", "Connect")
                                color: root.wifiDialogBusy ? Theme.fgMuted : Theme.accentInk
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); font.bold: true
                            }
                            MouseArea {
                                id: submitNetMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !root.wifiDialogBusy
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.submitWifiDialog()
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: settingsDialogOverlay
            anchors.fill: parent
            z: 11
            visible: root.settingsDialogMode !== ""

            onVisibleChanged: {
                if (!visible) return
                if (root.settingsDialogMode === "import") {
                    Qt.callLater(function() {
                        if (root.settingsDialogMode !== "import" || root.settingsBusy) return
                        importPathField.forceActiveFocus()
                        importPathField.selectAll()
                    })
                } else {
                    keyHandler.focus = true
                    keyHandler.forceActiveFocus()
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.closeSettingsDialog()
            }

            GlassSurface {
                id: settingsDialogCard
                anchors.centerIn: parent
                width: Math.min(460, parent.width - 48)
                height: settingsDialogCol.implicitHeight + 32
                radius: 16
                base: Theme.glassPanelStrong
                edge: Theme.glassBorderStrong
                borderWidth: 1
                highlight: true

                MouseArea { anchors.fill: parent; onClicked: {} }

                Column {
                    id: settingsDialogCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 10

                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Text {
                            text: root.settingsDialogMode === "reset" ? "󰆴" : "󰉋"
                            color: root.settingsDialogMode === "reset" ? Theme.red : Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                        Text {
                            Layout.fillWidth: true
                            text: root.settingsDialogMode === "reset" ? I18n.t("Сброс настроек", "Reset settings") : (root.themeTransfer ? I18n.t("Импорт темы", "Import theme") : I18n.t("Импорт настроек", "Import settings"))
                            color: Theme.fg
                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true
                        }
                    }

                    Text {
                        width: parent.width
                        visible: root.settingsDialogMode === "reset"
                        text: I18n.t("Вернуть оформление, панель, док, виджеты и цвета к значениям по умолчанию? Текущие настройки будут заменены.", "Restore the default appearance, bar, dock, widgets and colors? This replaces your settings.")
                        color: Theme.fgMuted
                        font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                        wrapMode: Text.WordWrap
                    }

                    Column {
                        width: parent.width
                        spacing: 4
                        visible: root.settingsDialogMode === "import"

                        Text {
                            text: I18n.t("Путь к файлу резервной копии (.json)", "Backup file path (.json)")
                            color: Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        Rectangle {
                            width: parent.width
                            height: 38
                            radius: 10
                            color: Theme.chipFill
                            border.color: importPathField.activeFocus ? Theme.accent : Theme.chipFillHover
                            border.width: importPathField.activeFocus ? 2 : 1
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                            TextField {
                                id: importPathField
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                enabled: !root.settingsBusy
                                text: root.settingsImportPath
                                placeholderText: I18n.t("Например, /home/user/Загрузки/fenestra-backup.json", "e.g. /home/user/Downloads/fenestra-backup.json")
                                placeholderTextColor: Theme.fgMuted
                                color: Theme.fg
                                font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                background: null
                                selectByMouse: true
                                onTextEdited: root.settingsImportPath = text
                                onAccepted: root.confirmSettingsDialog()
                                Keys.onPressed: (event) => {
                                    if (event.key === Qt.Key_Escape) { root.closeSettingsDialog(); event.accepted = true }
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            text: root.themeTransfer ? I18n.t("Из файла будут применены только стиль, цвета, стекло и шрифт.", "Only style, colors, glass and font will be imported.") : I18n.t("Настройки из файла заменят текущие. Поддерживаются копии, созданные кнопкой «Экспорт».", "This will replace your settings. Select a file created via Export.")
                            color: Theme.fgMuted
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)
                            wrapMode: Text.WordWrap
                        }
                    }

                    StatusMessage {
                        width: parent.width
                        visible: root.settingsDialogError !== ""
                        kind: "error"
                        compact: true
                        centered: false
                        title: root.settingsDialogError
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            visible: root.settingsBusy
                            text: root.settingsDialogMode === "reset" ? I18n.t("󰑓 Сброс…", "󰑓 Resetting…") : I18n.t("󰑓 Импорт…", "󰑓 Importing…")
                            color: Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}

                        Rectangle {
                            Layout.preferredWidth: 86
                            Layout.preferredHeight: 34
                            radius: 10
                            color: (cancelSettingsMouse.containsMouse && !root.settingsBusy) ? Theme.chipFillHover : Theme.chipFill
                            border.color: Theme.chipFillHover; border.width: 1
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                            Text {
                                anchors.centerIn: parent
                                text: I18n.t("Отмена", "Cancel")
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                            MouseArea {
                                id: cancelSettingsMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !root.settingsBusy
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.closeSettingsDialog()
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 128
                            Layout.preferredHeight: 34
                            radius: 10
                            color: {
                                if (root.settingsBusy) return Theme.chipFillHover
                                if (root.settingsDialogMode === "reset")
                                    return Theme.dangerButton(confirmSettingsMouse.containsMouse)
                                return Theme.accentButton(confirmSettingsMouse.containsMouse)
                            }
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                            Text {
                                anchors.centerIn: parent
                                text: root.settingsDialogMode === "reset"
                                    ? (root.settingsBusy ? I18n.t("Сброс…", "Resetting…") : I18n.t("Сбросить", "Reset"))
                                    : (root.settingsBusy ? I18n.t("Импорт…", "Importing…") : I18n.t("Импортировать", "Import"))
                                color: root.settingsBusy ? Theme.fgMuted : Theme.accentInk
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); font.bold: true
                            }
                            MouseArea {
                                id: confirmSettingsMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !root.settingsBusy
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.confirmSettingsDialog()
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: notifScheduleDialogOverlay
            anchors.fill: parent
            z: 12
            visible: root.notifScheduleDialogOpen

            onVisibleChanged: {
                if (!visible) return
                notifStartField.text = root.notifScheduleStartEdit
                notifEndField.text = root.notifScheduleEndEdit
                Qt.callLater(function() {
                    if (!root.notifScheduleDialogOpen) return
                    notifStartField.forceActiveFocus()
                    notifStartField.selectAll()
                })
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.closeNotifScheduleDialog()
            }

            GlassSurface {
                id: notifScheduleDialogCard
                anchors.centerIn: parent
                width: Math.min(420, parent.width - 48)
                height: notifSchedCol.implicitHeight + 32
                radius: 16
                base: Theme.glassPanelStrong
                edge: Theme.glassBorderStrong
                borderWidth: 1
                highlight: true

                MouseArea { anchors.fill: parent; onClicked: {} }

                Column {
                    id: notifSchedCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 16
                    spacing: 10

                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Text {
                            text: "󰅐"
                            color: Theme.accent
                            font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("Расписание DND", "DND schedule")
                            color: Theme.fg
                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true
                        }
                    }

                    Text {
                        width: parent.width
                        text: I18n.t("Время начала и конца в формате ЧЧ:ММ. Если конец раньше начала, интервал переходит через полночь.", "Enter start and end times in HH:MM format. An earlier end time means the schedule crosses midnight.")
                        color: Theme.fgMuted
                        font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                        wrapMode: Text.WordWrap
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 10

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                text: I18n.t("Начало", "Start")
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                            Rectangle {
                                width: parent.width
                                height: 38
                                radius: 10
                                color: Theme.chipFill
                                border.color: notifStartField.activeFocus ? Theme.accent : Theme.chipFillHover
                                border.width: notifStartField.activeFocus ? 2 : 1
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                                TextField {
                                    id: notifStartField
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    placeholderText: "22:00"
                                    placeholderTextColor: Theme.fgMuted
                                    color: Theme.fg
                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                    background: null
                                    selectByMouse: true
                                    onTextEdited: root.notifScheduleStartEdit = text
                                    onAccepted: root.confirmNotifScheduleDialog()
                                    Keys.onPressed: (event) => {
                                        if (event.key === Qt.Key_Escape) { root.closeNotifScheduleDialog(); event.accepted = true }
                                        else if (event.key === Qt.Key_Tab) { notifEndField.forceActiveFocus(); notifEndField.selectAll(); event.accepted = true }
                                    }
                                }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                text: I18n.t("Конец", "End")
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                            Rectangle {
                                width: parent.width
                                height: 38
                                radius: 10
                                color: Theme.chipFill
                                border.color: notifEndField.activeFocus ? Theme.accent : Theme.chipFillHover
                                border.width: notifEndField.activeFocus ? 2 : 1
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                                TextField {
                                    id: notifEndField
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    placeholderText: "08:00"
                                    placeholderTextColor: Theme.fgMuted
                                    color: Theme.fg
                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                    background: null
                                    selectByMouse: true
                                    onTextEdited: root.notifScheduleEndEdit = text
                                    onAccepted: root.confirmNotifScheduleDialog()
                                    Keys.onPressed: (event) => {
                                        if (event.key === Qt.Key_Escape) { root.closeNotifScheduleDialog(); event.accepted = true }
                                        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                                            notifStartField.forceActiveFocus(); notifStartField.selectAll(); event.accepted = true
                                        }
                                    }
                                }
                            }
                        }
                    }

                    StatusMessage {
                        width: parent.width
                        visible: root.notifScheduleError !== ""
                        kind: "error"
                        compact: true
                        centered: false
                        title: root.notifScheduleError
                    }

                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Item { Layout.fillWidth: true; height: 1 }

                        Rectangle {
                            Layout.preferredWidth: 86
                            Layout.preferredHeight: 34
                            radius: 10
                            color: cancelNotifSchedMouse.containsMouse ? Theme.chipFillHover : Theme.chipFill
                            border.color: Theme.chipFillHover; border.width: 1
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                            Text {
                                anchors.centerIn: parent
                                text: I18n.t("Отмена", "Cancel")
                                color: Theme.fgMuted
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)}
                            MouseArea {
                                id: cancelNotifSchedMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.closeNotifScheduleDialog()
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 104
                            Layout.preferredHeight: 34
                            radius: 10
                            color: Theme.accentButton(saveNotifSchedMouse.containsMouse)
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                            Text {
                                anchors.centerIn: parent
                                text: I18n.t("Сохранить", "Save")
                                color: Theme.accentInk
                                font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale); font.bold: true
                            }
                            MouseArea {
                                id: saveNotifSchedMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.confirmNotifScheduleDialog()
                            }
                        }
                    }
                }
            }
        }
    }
}
