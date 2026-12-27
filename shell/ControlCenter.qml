pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "player-selection.js" as PlayerSelection
import "AudioGraph.js" as AudioGraph
import "controlcenter"
import "controlcenter/SettingsSearch.js" as SettingsSearch

PanelWindow {
    id: root

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    visible: false
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    component DialogBody: PopupFormViewport {
        id: viewport
        default property alias fields: form.data
        anchors.fill: parent
        anchors.margins: Theme.popupInset
        contentHeight: form.implicitHeight
        signal dismissRequested()
        Keys.onEscapePressed: event => { dismissRequested(); event.accepted = true }

        Column {
            id: form
            width: viewport.width
            spacing: 10
        }
    }

    component DialogAction: Button {
        id: action
        property bool primary: false
        property bool danger: false
        Layout.minimumWidth: 0
        Layout.preferredWidth: implicitWidth
        Layout.preferredHeight: Math.max(34, implicitHeight)
        horizontalPadding: 14
        verticalPadding: 7
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        font.family: FontConfig.family
        font.pixelSize: Math.round(11 * FontConfig.scale)
        font.bold: primary
        // Enter and Space activate the focused button, never a global default.
        Keys.onReturnPressed: event => { if (!event.isAutoRepeat) clicked(); event.accepted = true }
        Keys.onEnterPressed: event => { if (!event.isAutoRepeat) clicked(); event.accepted = true }
        contentItem: Text {
            text: action.text
            font: action.font
            textFormat: Text.PlainText
            color: action.enabled && action.primary ? Theme.accentInk : Theme.fgMuted
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 10
            color: !action.enabled ? Theme.chipFillHover : action.danger ? Theme.dangerButton(action.hovered || action.down)
                 : action.primary ? Theme.accentButton(action.hovered || action.down) : action.hovered || action.down ? Theme.chipFillHover : Theme.chipFill
            border.width: action.activeFocus ? 2 : 1
            border.color: action.activeFocus ? (action.primary ? Theme.fg : Theme.accent) : action.primary ? "transparent" : Theme.chipFillHover
        }
    }

    // The legacy, dark-mode Settings lens remains compatible with its old
    // dedicated namespace. The v2 compositor supports the palette-adaptive
    // material on either light or dark backgrounds.
    readonly property bool useGlassLayer: nativeBackdrop.engaged
    readonly property color labelInk: Theme.glassPanelInk
    readonly property color detailInk: Theme.glassPanelMutedInk
    // Colors and Theme Studio share this raised reading group. Use the
    // panel pigment, not an extra white film: the group remains translucent
    // and adds coverage only where controls and small labels need contrast.
    // Classic and Material keep their existing chip fill unchanged.
    readonly property color groupFill: {
        if (!Theme.glassEnabled) return Theme.chipFill
        const existing = panel.glassCoverage
        const needed = Math.min(1, Theme.glassPanelCoverageFloor + 0.02)
        const local = Math.max(0.12, (needed - existing) / Math.max(0.001, 1 - existing))
        return Theme.glassTint(Theme.glassPanelTone, Math.min(0.98, local))
    }

    NativePanelBackdrop {
        id: nativeBackdrop
        host: root
        target: panel
        cornerRadius: panel.radius
        requested: Theme.controlCenterRefraction
        presenting: panel.presentationProgress > 0
        legacySettings: !Theme.nativeGlassAvailable
    }

    BackgroundEffect.blurRegion: Region {
        Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur && !nativeBackdrop.layerRequested && panel.presentationProgress > 0 ? panel : null; radius: panel.radius }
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
    readonly property Loader activeLoader: pageRepeater.count ? pageRepeater.itemAt(pageIndex(currentPage)) : null
    readonly property Item activePage: activeLoader?.item ?? null
    readonly property var gridNavigation: activePage && activePage.hasOwnProperty("gridNavigation")
        ? activePage.gridNavigation : null
    readonly property real activePageContentHeight: {
        var it = root.activePage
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
        { page: "general", label: I18n.t("Язык интерфейса", "Interface language"), kw: "language язык русский английский english ru en" },
        { page: "bluetooth", label: "Bluetooth", kw: "bt блютуз блютус устройства сопряжение pair devices" },
        { page: "network", label: "Wi-Fi", kw: "вайфай беспроводная сеть wifi вкл выкл радио" },
        { page: "network", label: I18n.t("Wi-Fi сети", "Wi-Fi networks"), kw: "wifi networks wi-fi сети список доступные подключиться точка доступа" },
        { page: "network", label: I18n.t("Пароль Wi-Fi", "Wi-Fi password"), kw: "wifi wi-fi password пароль ввод пароля подключение сеть" },
        { page: "network", label: I18n.t("Скрытая сеть", "Hidden network"), kw: "hidden ssid подключиться" },
        { page: "network", label: I18n.t("Забыть сеть", "Forget network"), kw: "удалить подключение" },
        { page: "network", label: I18n.t("Сохранённые сети", "Saved networks"), kw: "saved networks сохраненные сети профили известные подключения" },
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
        { page: "layoutstudio", label: I18n.t("Студия раскладки", "Layout Studio"), kw: "layout studio desktop arrangement рабочий стол раскладка схема док виджеты" },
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
        { page: "appthemes", label: I18n.t("Темы приложений", "App themes"), kw: "matugen sync browser firefox chromium kitty gtk neovim палитра оформление приложения синхронизация" },
        { page: "colors", label: I18n.t("Тема", "Theme"), kw: "цвета палитра theme colors import export profile palette импорт экспорт профиль оформление внешний вид appearance" },
        { page: "colors", label: I18n.t("Стиль интерфейса", "Interface style"), kw: "стекло glass classic material ui материал стиль ui" },
        { page: "animations", label: I18n.t("Анимации интерфейса", "Interface animations"), kw: "анимации интерфейса interface animations motion animation animations движение анимации эффекты transition transitions переходы material expressive плавность" },
        { page: "animations", label: I18n.t("Скорость анимаций", "Animation speed"), kw: "скорость анимаций animation speed motion speed duration длительность ускорить замедлить slow fast" },
        { page: "animations", label: I18n.t("Характер движения", "Motion profile"), kw: "характер движения motion profile preset calm standard expressive reduced motion уменьшение движения без движения анимации спокойные выразительные" },
        { page: "colors", label: I18n.t("Автоподбор цветов", "Automatic colors"), kw: "matugen обои waypaper динамическая палитра" },
        { page: "colors", label: I18n.t("Пресеты цветов", "Color presets"), kw: "catppuccin nord gruvbox dracula палитры" },
        { page: "colors", label: I18n.t("Размытие и прозрачность", "Blur and transparency"), kw: "blur auto contrast glass прозрачность стекло эффект автоконтраст" },
        { page: "fonts", label: I18n.t("Шрифт интерфейса", "Interface font"), kw: "шрифт fonts font typeface начертание" },
        { page: "fonts", label: I18n.t("Доступные шрифты", "Available fonts"), kw: "nerd font jetbrains fira hack список" },
        { page: "fonts", label: I18n.t("Размер шрифта", "Font size"), kw: "масштаб scale крупнее мельче" },
        { page: "fonts", label: I18n.t("Сбросить шрифт", "Reset font"), kw: "reset вернуть по умолчанию" },
        { page: "updates", label: I18n.t("Обновления Pacman", "Pacman updates"), kw: "система updates пакеты pacman обновить" },
        { page: "updates", label: I18n.t("Проверить пакеты", "Check packages"), kw: "checkupdates проверка список пакетов" },
        { page: "updates", label: I18n.t("Обновить систему", "Update system"), kw: "upgrade pacman -Syu установка" },
        { page: "shellupdates", label: I18n.t("Обновления Fenestra", "Fenestra updates"), kw: "shell updates fenestra updates version git github master release changelog оболочка обновления оболочки обновление фенестра обновления фенестры версия журнал изменений" },
        { page: "power", label: I18n.t("Профиль питания", "Power profile"), kw: "система system power profile производительность эконом" },
        { page: "power", label: I18n.t("Блокировка", "Lock screen"), kw: "lock экран заблокировать" },
        { page: "power", label: I18n.t("Выход и перезагрузка", "Sign out and restart"), kw: "logout reboot shutdown выключить" },
        { page: "diagnostics", label: I18n.t("Диагностика", "Diagnostics"), kw: "diagnostics doctor recovery safe mode ошибки диагностика безопасный режим" },
        { page: "general", label: I18n.t("Общие настройки", "General settings"), kw: "система общие информация settings настройки control center центр управления контрольный центр" },
        { page: "general", label: I18n.t("Скриншоты и запись", "Screenshots and recording"), kw: "папка скриншотов запись экрана screenshot" },
        { page: "general", label: I18n.t("Устройство", "Device"), kw: "железо cpu ram gpu информация" },
        { page: "general", label: I18n.t("Раскладка клавиатуры", "Keyboard layout"), kw: "keyboard layout язык en ru" }
    ]
    readonly property var searchResults: SettingsSearch.rank(root.searchQuery, root.searchIndex)
    onSearchQueryChanged: root.searchCursor = 0
    onSearchResultsChanged: root.searchCursor = Math.max(0, Math.min(searchCursor, searchResults.length - 1))
    function labelForPage(id) {
        const entry = pages[pageIndex(id)]
        const group = entry.parentId ? pages[pageIndex(entry.parentId)] : entry
        return group.section ? group.section + " › " + entry.label : entry.label
    }
    function gotoSearchResult(id) {
        selectPage(id)
    }
    function clearSearch() { root.searchQuery = "" }

    // Открывает ЦУ с уже введённым поисковым запросом (IPC `search`).
    function openSearch(query) {
        if (inlineDialogOpen) return
        root.visible = true
        searchInput.text = query
        root.searchQuery = query
        searchInput.forceActiveFocus()
    }

    property string currentPage: "network"
    // Keep the launcher index available at startup, but build the sidebar and
    // page loaders only on first use. Retain the last page across reopenings.
    property var loadedPages: ({})
    readonly property bool pagesInitialized: Object.keys(loadedPages).length > 0
    function ensureCurrentPage() {
        if (loadedPages[currentPage] !== true)
            loadedPages = Object.assign({}, loadedPages, { [currentPage]: true })
    }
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
            for (let i = 0; i < n.length; i++) list.push(n[i])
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
    readonly property bool inlineDialogOpen: wifiDialogOpen || settingsDialogMode !== "" || notifScheduleDialogOpen
    function dismissTopLayer() {
        if (wifiDialogOpen) closeWifiDialog()
        else if (settingsDialogMode !== "") closeSettingsDialog()
        else if (notifScheduleDialogOpen) closeNotifScheduleDialog()
        else root.visible = false
    }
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
    readonly property int devUpdatesCount: UpdatesService.lastCheck ? UpdatesService.count : -1
    property var player: null
    property string mediaTitle: ""
    property string mediaArtist: ""
    property string mediaArt: ""
    property bool mediaPlaying: false
    property string activeColorPreset: ""
    property string colorMode: "dark"
    property alias wallpaperColorMode: root.colorMode
    readonly property string displayColorMode: themeApplyBusy ? matugenApplyProc.pendingMode : colorMode
    property bool themeApplyBusy: false
    property string themeApplyStatus: ""
    property string themeApplyMessage: ""
    property string themeApplyName: ""
    property string themeWallpaperPath: ""
    property double wallpaperRetryAfter: 0
    readonly property string wallpaperOutput: root.screen?.name || ""
    readonly property string repoDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, ""))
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
    readonly property var colorVariantPresets: [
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

    // Stable families for the Colors page; legacy variant IDs remain valid
    // when reading settings or selecting a fixed palette in Theme Studio.
    readonly property var presetFamilyAliases: ({
        "catppuccin-mocha": "catppuccin", "catppuccin-latte": "catppuccin",
        "rose-pine-dawn": "rose-pine", "gruvbox-light": "gruvbox",
        "solarized-dark": "solarized", "solarized-light": "solarized",
        "nord-light": "nord", "peach-light": "peach"
    })
    function presetFamilyId(id) { return root.presetFamilyAliases[id] || id }
    readonly property var colorPresets: colorVariantPresets.filter(p => p.mode !== "light")
        .map(p => Object.assign({}, p, { id: root.presetFamilyId(p.id),
            name: p.id === "catppuccin-mocha" ? "Catppuccin" : p.name }))
    function colorPresetById(id) {
        return root.colorPresets.find(p => p.id === root.presetFamilyId(id)) || null
    }
    function colorPresetVariant(preset, mode) {
        if (!preset || preset.kind === "wallpaper") return preset
        const family = root.presetFamilyId(preset.id)
        const variant = root.colorVariantPresets.find(p => root.presetFamilyId(p.id) === family && p.mode === mode)
        if (variant) return variant
        // Families with only a dark fixed variant use the same seed through
        // Matugen in light mode, rather than reapplying a dark palette.
        const base = root.colorVariantPresets.find(p => root.presetFamilyId(p.id) === family)
        return base ? Object.assign({}, base, { mode: mode, kind: "", palette: null }) : null
    }
    function setColorMode(mode) {
        if ((mode !== "dark" && mode !== "light") || mode === root.colorMode
                || root.themeApplyBusy || root.studioPending || root.settingsBusy) return
        const selected = root.colorPresetById(root.activeColorPreset) || root.colorPresets[0]
        root.applyColorPreset(selected, mode)
    }

    readonly property var pages: [
        { id: "network", file: "CCNetworkPage.qml", icon: "󰖩", label: "Wi-Fi", section: I18n.t("Сеть", "Network") },
        { id: "bluetooth", file: "CCBluetoothPage.qml", icon: "󰂯", label: "Bluetooth", parentId: "network" },
        { id: "audio", file: "CCAudioPage.qml", icon: "󰕾", label: I18n.t("Звук", "Sound") },
        { id: "display", file: "CCDisplayPage.qml", icon: "󰃟", label: I18n.t("Дисплей", "Display") },
        { id: "notifications", file: "CCNotificationsPage.qml", icon: "󰂚", label: I18n.t("Уведомления", "Notifications") },
        { id: "layoutstudio", file: "CCLayoutStudioPage.qml", icon: "󰉢", label: I18n.t("Студия раскладки", "Layout Studio"), section: I18n.t("Рабочий стол", "Desktop") },
        { id: "bar", file: "CCBarPage.qml", icon: "󰕰", label: I18n.t("Бар", "Bar"), parentId: "layoutstudio" },
        { id: "dock", file: "CCDockPage.qml", icon: "󰅒", label: I18n.t("Док", "Dock"), parentId: "layoutstudio" },
        { id: "widgets", file: "CCWidgetsPage.qml", icon: "󰥔", label: I18n.t("Виджеты", "Widgets"), parentId: "layoutstudio" },
        { id: "colors", file: "CCColorsPage.qml", icon: "󰏘", childIcon: "󰸌", label: I18n.t("Цвета", "Colors"), section: I18n.t("Внешний вид", "Appearance") },
        { id: "fonts", file: "CCFontsPage.qml", icon: "󰛖", label: I18n.t("Шрифты", "Fonts"), parentId: "colors" },
        { id: "appthemes", file: "CCAppThemesPage.qml", icon: "󰏘", label: I18n.t("Темы приложений", "App themes"), parentId: "colors" },
        { id: "animations", file: "CCAnimationsPage.qml", icon: "󰑮", label: I18n.t("Анимации", "Animations"), parentId: "colors" },
        { id: "studio", file: "CCThemeStudioPage.qml", icon: "󰉼", label: I18n.t("Мои темы", "My themes"), parentId: "colors", legacyNavigation: true },
        // Keep the System group keyed by its existing power route; General is its first child.
        { id: "general", file: "CCGeneralPage.qml", icon: "󰒓", label: I18n.t("Общие", "General"), parentId: "power" },
        { id: "power", file: "CCPowerPage.qml", icon: "󰍹", childIcon: "󰐥", label: I18n.t("Питание", "Power"), section: I18n.t("Система", "System") },
        { id: "updates", file: "CCUpdatesPage.qml", icon: "󰏖", label: "Pacman", parentId: "power" },
        { id: "shellupdates", file: "CCShellUpdatesPage.qml", icon: "󰚰", label: I18n.t("Обновления Fenestra", "Fenestra updates"), parentId: "power" },
        { id: "diagnostics", file: "CCDiagnosticsPage.qml", icon: "󰒓", label: I18n.t("Диагностика", "Diagnostics"), parentId: "power" },
        { id: "capture", file: "CCCapturePage.qml", icon: "󰄀", label: I18n.t("Захват", "Capture"), parentId: "power", legacyNavigation: true },
        { id: "profiles", file: "CCProfilesPage.qml", icon: "󰒓", childIcon: "󰉢", label: I18n.t("Профили и сессии", "Profiles & sessions"), section: I18n.t("Дополнительно", "Advanced"), legacyNavigation: true },
        { id: "automation", file: "CCAutomationPage.qml", icon: "󰒓", label: I18n.t("Автоматизация", "Automation"), parentId: "profiles", legacyNavigation: true },
        { id: "extensions", file: "CCExtensionsPage.qml", icon: "󰏗", label: I18n.t("Расширения", "Extensions"), parentId: "profiles", legacyNavigation: true }
    ]

    // Stable page IDs serve search, IPC and the keyboard. Only the sidebar
    // collapses child pages into the corresponding section.
    readonly property var sections: pages.filter(p => !p.parentId
        && (!p.legacyNavigation || p.id === root.sectionId))
    readonly property var currentEntry: pages[pageIndex(currentPage)]
    readonly property string sectionId: currentEntry.parentId || currentEntry.id
    readonly property var sectionEntry: pages[pageIndex(sectionId)]
    // Keep retired page IDs for existing IPC callers and saved extension links.
    // Only an explicit legacy-route open temporarily reveals its own row.
    function navigationPageVisible(page) {
        return !page.legacyNavigation || page.id === root.currentPage
    }
    readonly property var sectionTabs: sectionEntry.section
        ? pages.filter(p => (p.id === sectionId || p.parentId === sectionId) && root.navigationPageVisible(p)) : []

    readonly property int menuHeight: CCDesign.menuHeight
    property int shortcutIndex: 0
    property var expanded: ({})
    readonly property var menuRows: {
        const rows = []
        for (const section of sections) {
            if (section.section) {
                rows.push({ id: section.id, title: section.section, icon: section.icon, group: true })
                for (const child of pages.filter(p => (p.id === section.id || p.parentId === section.id) && root.navigationPageVisible(p)))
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
        if (inlineDialogOpen) return false
        for (let i = 0; i < pages.length; i++) {
            if (pages[i].id === id) {
                selectPage(id)
                visible = true
                return true
            }
        }
        return false
    }

    function openAndClose(target) {
        if (target instanceof BarPopupWindow) target.openOn(root.screen)
        // Plain popups (e.g. Clipboard) need the same focus handoff and
        // reversible close as their dedicated hotkey, not just visibility.
        else if (target instanceof PopupPanel) target.showPanel()
        else if (target && target === root.appLauncher && target.opened !== undefined) target.opened = true
        else if (target) target.visible = true
        root.visible = false
    }

    function pageIndex(id) {
        for (let i = 0; i < pages.length; i++) if (pages[i].id === id) return i
        return 0
    }

    function moveSidebar(delta) {
        var i = pageIndex(currentPage) + delta
        if (i < 0) i = pages.length - 1
        if (i >= pages.length) i = 0
        currentPage = pages[i].id
        contentFocusIndex = 0
        navZone = "sidebar"
    }

    // Pointer gestures may start while the sidebar search still owns key focus.
    function cancelPageInteraction() {
        const p = root.activePage
        return p && typeof p.cancelInteraction === "function" && p.cancelInteraction()
    }

    function activateFocused() {
        const item = gridNavigation?.itemAt(contentFocusIndex)
        if (!item || !item.enabled) return
        // AbstractButton.click() also toggles a checkable control.
        if (typeof item.click === "function") item.click()
        else if (typeof item.activate === "function") item.activate()
        else if (typeof item.clicked === "function") item.clicked()
    }

    onVisibleChanged: {
        if (visible) {
            ensureCurrentPage()
            revealPage(currentPage)
            navZone = "sidebar"
            shortcutIndex = 0
            contentFocusIndex = 0
            searchQuery = ""
            searchInput.text = ""
            keyHandler.forceActiveFocus()
            if (currentPage === "network") refreshNetwork()
            if (currentPage === "audio") refreshBatteries()
            if (currentPage === "bluetooth") { BluetoothService.refresh(); BluetoothService.refreshDevices() }
            if (currentPage === "general") refreshDeviceInfo()
        } else {
            root.discardStudioPreview()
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
        if (currentPage !== "studio") root.discardStudioPreview()
        revealPage(currentPage)
        contentFocusIndex = 0
        ensureCurrentPage()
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
    function outputNodes() { return AudioGraph.outputs(root.nodes) }
    function inputNodes() { return AudioGraph.inputs(root.nodes) }
    function streamNodes() { return AudioGraph.streams(root.nodes) }
    function streamLabel(n) { return AudioGraph.label(n, I18n.t("Приложение", "Application")) }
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
        wifiToggleProc.command = ["bash", "-c", "nmcli radio wifi " + (root.netWifiEnabled ? "off" : "on")]
        wifiToggleProc.running = true
    }
    function isOpenWifi(net) {
        if (!net) return false
        var sec = ((net.security || "") + "").trim().toLowerCase()
        return sec === "" || sec === "--" || sec === "none"
    }
    function openWifiDialog(mode, ssid) {
        if (root.inlineDialogOpen) return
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
        if (root.settingsBusy || root.inlineDialogOpen || root.studioPending) return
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
            let p = (root.settingsImportPath || "").trim()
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
        if (root.inlineDialogOpen) return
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
    // Only palettes with ready-to-use color values can be previewed without
    // running Matugen or writing its configuration.
    // These optional Studio variants use the named palettes' fixed swatches.
    // The existing Colors page still generates its seed-based variants.
    readonly property var studioPaletteVariants: ({
        "nord": {"bg":"#2e3440","surface":"#3b4252","surface1":"#434c5e","overlay":"#4c566a","fg":"#eceff4","fgMuted":"#d8dee9","accent":"#88c0d0","accent2":"#81a1c1","green":"#a3be8c","yellow":"#ebcb8b","orange":"#d08770","red":"#bf616a","mauve":"#b48ead","pink":"#b48ead","teal":"#8fbcbb","sky":"#8fbcbb"},
        "rose-pine": {"bg":"#191724","surface":"#1f1d2e","surface1":"#26233a","overlay":"#524f67","fg":"#e0def4","fgMuted":"#908caa","accent":"#c4a7e7","accent2":"#eb6f92","green":"#9ccfd8","yellow":"#f6c177","orange":"#f6c177","red":"#eb6f92","mauve":"#c4a7e7","pink":"#eb6f92","teal":"#31748f","sky":"#9ccfd8"},
        "catppuccin-latte": {"bg":"#eff1f5","surface":"#e6e9ef","surface1":"#dce0e8","overlay":"#9ca0b0","fg":"#4c4f69","fgMuted":"#6c6f85","accent":"#1e66f5","accent2":"#8839ef","green":"#40a02b","yellow":"#df8e1d","orange":"#fe640b","red":"#d20f39","mauve":"#8839ef","pink":"#ea76cb","teal":"#179299","sky":"#04a5e5"},
        "solarized-light": {"bg":"#fdf6e3","surface":"#eee8d5","surface1":"#e7e1d1","overlay":"#93a1a1","fg":"#073642","fgMuted":"#586e75","accent":"#268bd2","accent2":"#2aa198","green":"#657b00","yellow":"#876500","orange":"#cb4b16","red":"#dc322f","mauve":"#6c71c4","pink":"#d33682","teal":"#2aa198","sky":"#268bd2"}
    })
    readonly property var studioPalettes: colorVariantPresets.filter(preset => preset.kind === "custom" && preset.palette)
        .concat(colorVariantPresets.filter(preset => root.studioPaletteVariants[preset.id])
            .map(preset => Object.assign({}, preset, { palette: root.studioPaletteVariants[preset.id] })))
    readonly property bool studioEditable: visible && currentPage === "studio"
        && !studioPending && !themeApplyBusy && !settingsBusy
    property var studioPending: null
    property bool studioSaveFailed: false

    function stageStudioPreview(changes) {
        if (!root.studioEditable) return
        const draft = Theme.studioDraft || {}
        const style = changes.style ?? draft.style
        const font = changes.font ?? draft.font
        const scale = changes.fontScale ?? draft.fontScale
        const presetId = changes.presetId ?? draft.preset?.id
        const preset = root.studioPalettes.find(entry => entry.id === presetId) ?? null
        const nextStyle = (style === "glass" || style === "classic" || style === "material")
            && (style !== Theme.uiStyle || !!AutomationService.style) ? style : ""
        // Matugen may have produced a different palette with the same preset ID.
        const nextPreset = preset && Object.keys(preset.palette)
            .some(key => String(preset.palette[key]).toLowerCase()
                !== String(Theme.matugenColors[key] || "").toLowerCase()) ? preset : null
        const nextFont = FontConfig.isValidFamily(font) && font !== FontConfig.savedFamily ? font : ""
        const nextScale = scale !== null && scale !== undefined && scale !== FontConfig.savedScale
            ? FontConfig.clampScale(scale) : null
        root.studioSaveFailed = false
        Theme.studioDraft = nextStyle || nextPreset || nextFont || nextScale !== null
            ? { style: nextStyle, preset: nextPreset, font: nextFont, fontScale: nextScale } : null
    }

    function commitStudioStyleAndFont(draft) {
        if (draft.style) Theme.setUiStyle(draft.style)
        FontConfig.setAppearance(draft.font, draft.fontScale)
    }

    function discardStudioPreview() {
        Theme.studioDraft = null
        root.studioSaveFailed = false
    }

    function applyStudioPreview() {
        if (!root.studioEditable || !Theme.studioDraft) return
        const draft = Theme.studioDraft
        if (!draft.preset) {
            root.commitStudioStyleAndFont(draft)
            root.discardStudioPreview()
            return
        }
        // Keep the staged selection until the atomic palette write completes.
        // On failure neither the style nor the active preset is committed.
        root.studioPending = draft
        studioPaletteFile.setText(JSON.stringify(draft.preset.palette, null, 2) + "\n")
    }

    FileView {
        id: studioPaletteFile
        path: root.matugenColorsPath
        atomicWrites: true
        printErrors: false
        onSaved: {
            const draft = root.studioPending
            if (!draft) return
            Theme.loadMatugenText(JSON.stringify(draft.preset.palette), false)
            root.activeColorPreset = root.presetFamilyId(draft.preset.id)
            root.colorMode = draft.preset.mode === "light" ? "light" : "dark"
            root.saveColorPresets()
            root.commitStudioStyleAndFont(draft)
            Theme.reloadMatugenColors()
            root.studioPending = null
            root.discardStudioPreview()
        }
        onSaveFailed: error => {
            if (!root.studioPending) return
            root.studioPending = null
            root.studioSaveFailed = root.visible && root.currentPage === "studio"
            console.warn("Could not save Theme Studio palette", error)
        }
    }

    function applyColorPreset(preset, requestedMode, automaticRefresh) {
        if (!preset || root.studioPending || root.themeApplyBusy || root.settingsBusy) return
        const mode = requestedMode === "light" || requestedMode === "dark" ? requestedMode : root.colorMode
        const variant = root.colorPresetVariant(preset, mode)
        if (!variant) return
        matugenApplyProc.pendingId = root.presetFamilyId(preset.id)
        matugenApplyProc.pendingMode = mode
        matugenApplyProc.automaticRefresh = automaticRefresh === true
        root.themeApplyName = preset.name || preset.id || ""
        root.themeApplyBusy = true
        root.themeApplyStatus = ""
        root.themeApplyMessage = I18n.t("Применение: ", "Applying: ") + root.themeApplyName + "..."
        let cmd = ["python3", root.repoDir + "/tools/matugen-palette.py",
                   "--config-dir", root.configDir, "--mode", mode]
        if (variant.kind === "custom" && variant.palette)
            cmd = cmd.concat(["--custom-json", JSON.stringify(variant.palette)])
        else if (variant.kind === "wallpaper")
            cmd = cmd.concat(["--wallpaper", "--waypaper-config", root.configHome + "/waypaper/config.ini", "--output", root.wallpaperOutput])
        else {
            cmd = cmd.concat(["--seed", variant.seed])
            if (variant.type) cmd = cmd.concat(["--scheme", variant.type])
        }
        matugenApplyProc.command = cmd
        matugenApplyProc.running = true
    }

    function saveColorPresets() {
        // Keep wallpaperMode as a compatibility mirror for older exports.
        const json = JSON.stringify({ active: root.activeColorPreset, colorMode: root.colorMode,
                                     wallpaperMode: root.colorMode }, null, 2)
        colorPresetWriteView.setText(json + "\n")
    }

    // Precomputed using Matugen 4.2 (outline, secondary, primary); no new processes per tile.
    readonly property var generatedSwatches: ({
        "stone-trio": {"dark": ["#8a9296", "#b3cad4", "#88d1ec"], "light": ["#70787c", "#4c626a", "#07677f"]},
        "catppuccin": {"dark": ["#8e9099", "#bdc7dc", "#a8c8ff"], "light": ["#757680", "#585e72", "#4a5c92"]},
        "nord": {"dark": ["#899295", "#b2cbd2", "#85d2e7"], "light": ["#73777f", "#535f70", "#37618e"]},
        "kanagawa": {"dark": ["#8e9099", "#bec6dc", "#acc7ff"], "light": ["#74777f", "#565e71", "#435e91"]},
        "gruvbox": {"dark": ["#9b8f80", "#dbc3a1", "#f1be6d"], "light": ["#807567", "#6e5b40", "#7d570e"]},
        "rose-pine": {"dark": ["#958e99", "#cfc1da", "#d8bafb"], "light": ["#7b757f", "#655a6f", "#6c538b"]},
        "dracula": {"dark": ["#958e99", "#cec2da", "#d6bbfb"], "light": ["#7b757f", "#645a70", "#6b538c"]},
        "tokyo-night": {"dark": ["#8e9099", "#bfc6dc", "#aec6ff"], "light": ["#757780", "#575e71", "#455e91"]},
        "everforest": {"dark": ["#8f9285", "#c0caac", "#b4d088"], "light": ["#75786c", "#586249", "#4e662a"]},
        "solarized": {"dark": ["#8c9198", "#b9c8da", "#9bcbfb"], "light": ["#72777f", "#51606f", "#30628c"]},
        "peach": {"dark": ["#9f8d83", "#e5bfa9", "#ffb689"], "light": ["#85736d", "#77574b", "#8e4d30"]},
        "red": {"dark": ["#9e8c8f", "#e3bdc5", "#ffb1c4"], "light": ["#847376", "#75565d", "#8d4a5d"]},
        "mono": {"dark": ["#919191", "#c6c6c6", "#ffffff"], "light": ["#777777", "#5e5e5e", "#000000"]}
    })

    function presetSwatches(preset) {
        if (!preset) return []
        if (root.activeColorPreset === root.presetFamilyId(preset.id) && !root.themeApplyBusy)
            return [Theme.color("overlay"), Theme.color("accent2"), Theme.color("accent")]
        const variant = root.colorPresetVariant(preset, root.displayColorMode)
        if (!variant) return []
        if (variant.palette)
            return [variant.palette.overlay || "#6c7086", variant.palette.accent2 || "#b4befe", variant.palette.accent || "#89b4fa"]
        const preview = root.generatedSwatches[root.presetFamilyId(preset.id)]?.[root.displayColorMode]
        if (preview) return preview
        if (variant.swatches && variant.swatches.length >= 3) return variant.swatches
        return [variant.seed || "#6c7086", variant.seed || "#b4befe", variant.seed || "#89b4fa"]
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
        command: ["bash", "-c",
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
                for (let i = 0; i < lines.length; i++) {
                    let line = (lines[i] || "").trim()
                    if (line === "") continue
                    let parts = line.split("\t")
                    let name = (parts[0] || I18n.headphones).trim()
                    let label = ""
                    let pct = NaN
                    if (parts.length >= 3) { label = (parts[1] || "").trim(); pct = parseInt(parts[2]) }
                    else { pct = parseInt(parts[1]) }
                    if (isNaN(pct)) continue
                    let shownName = label && label !== "" && label.toLowerCase() !== "battery" ? name + " (" + label + ")" : name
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
                for (let s = 0; s < savedLines.length; s++) {
                    let sl = (savedLines[s] || "").trim()
                    if (sl === "") continue
                    let sp = sl.split("\t")
                    if ((sp[0] || "") !== "") savedMap[sp[0]] = sp[1] || sp[0]
                }
                var bySsid = {}
                var out = []
                for (let i = 0; i < lines.length; i++) {
                    let line = (lines[i] || "").trim()
                    if (line === "") continue
                    let parts = line.split(":")
                    let inUse = parts[0] === "*"
                    let ssid = parts[1] || ""
                    if (ssid === "") continue
                    let sig = parseInt(parts[2] || "0")
                    if (isNaN(sig)) sig = 0
                    let sec = parts.slice(3).join(":") || ""
                    let existing = bySsid[ssid]
                    if (existing) {
                        if (sig > existing.signal) existing.signal = sig
                        if (inUse) existing.inUse = true
                        continue
                    }
                    let savedName = savedMap[ssid]
                    let net = {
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
    Process { id: wifiToggleProc; command: ["bash", "-c", "nmcli radio wifi on"]; running: false; onExited: root.refreshNetwork() }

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
                        else cancelSettingsBtn.forceActiveFocus()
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
                for (let i = 0; i < lines.length; i++) {
                    let line = (lines[i] || "").replace(/\r/g, "").trim()
                    if (line === "") continue
                    let p = line.split("\t")
                    let key = p[0] || ""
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
                        let gv = p.slice(1).join("\t").trim()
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
        command: ["bash", "-c", "command -v sensors >/dev/null 2>&1 && sensors -j 2>/dev/null || echo '{}'"]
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
                    let j = JSON.parse(txt || "{}")
                    for (let chip in j) {
                        if (!j.hasOwnProperty(chip)) continue
                        let obj = j[chip]
                        if (chip.indexOf("coretemp") === 0 || chip.indexOf("k10temp") === 0 || chip.indexOf("cpu") !== -1) {
                            for (let k in obj) {
                                if (!obj.hasOwnProperty(k) || k === "Adapter") continue
                                let v = obj[k]
                                if (v && typeof v === "object") {
                                    for (let sk in v) {
                                        if (sk.indexOf("temp") === 0 && sk.indexOf("_input") !== -1) {
                                            temps.push({ label: chip.indexOf("coretemp") === 0 ? "CPU " + k : k, value: Number(v[sk]), max: Number(v[sk.replace("_input", "_max")] || v[sk.replace("_input", "_crit")] || 100) })
                                        }
                                    }
                                }
                            }
                        }
                        if (chip.indexOf("amdgpu") === 0) {
                            for (let ak in obj) {
                                if (!obj.hasOwnProperty(ak) || ak === "Adapter") continue
                                let av = obj[ak]
                                if (ak === "edge" && av && av.temp1_input !== undefined) root.devGpuEdgeTemp = Number(av.temp1_input)
                                if (ak === "PPT" && av && av.power1_input !== undefined) root.devGpuPowerW = Number(av.power1_input)
                                if (ak === "sclk" && av && av.freq1_input !== undefined) root.devGpuSclkMhz = Number(av.freq1_input) / 1000000
                                if (ak === "mclk" && av && av.freq2_input !== undefined) root.devGpuMclkMhz = Number(av.freq2_input) / 1000000
                                if (av && typeof av === "object") {
                                    for (let ask in av) {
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

    function applyColorPresetsText(txt, fromDefault) {
        var text = (txt || "").trim()
        if (text === "") return false
        try {
            let obj = JSON.parse(text)
            if (!obj || typeof obj !== "object" || Array.isArray(obj)) return false
            const oldId = typeof obj.active === "string" ? obj.active : "wallpaper"
            const oldVariant = root.colorVariantPresets.find(p => p.id === oldId)
            root.activeColorPreset = root.colorPresetById(oldId)?.id || "wallpaper"
            // Legacy wallpaperMode was unrelated to named palettes: recover
            // the selected variant's own mode first, then the wallpaper mode.
            root.colorMode = obj.colorMode === "light" || obj.colorMode === "dark" ? obj.colorMode
                : oldVariant && oldVariant.mode !== "dynamic" ? oldVariant.mode
                : obj.wallpaperMode === "light" ? "light" : "dark"
            if (fromDefault || obj.active !== root.activeColorPreset || obj.colorMode !== root.colorMode)
                saveColorPresets()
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
        property string pendingId: ""
        property string pendingMode: "dark"
        property bool automaticRefresh: false
        command: ["true"]
        running: false
        onStarted: { root.themeApplyBusy = true }
        onExited: (code, status) => {
            if (code === 0) {
                Theme.reloadMatugenColors()
                root.wallpaperRetryAfter = 0
                root.activeColorPreset = matugenApplyProc.pendingId
                root.colorMode = matugenApplyProc.pendingMode
                root.saveColorPresets()
                root.themeApplyStatus = "ok"
                root.themeApplyMessage = I18n.t("Применено: ", "Applied: ") + (root.themeApplyName || I18n.t("тема", "theme"))
            } else {
                root.themeApplyStatus = "error"
                let msg = I18n.t("Ошибка применения", "Could not apply")
                // A wallpaper that changed mid-generation is not a broken
                // source. Retry the current image on the next normal probe.
                if (matugenApplyProc.automaticRefresh)
                    root.wallpaperRetryAfter = code === 7 ? 0 : Date.now() + 30000
                if (code === 2) msg = I18n.t("Не найдены текущие обои", "Current wallpaper not found")
                else if (code === 7) msg = I18n.t("Обои сменились, повтори автоподбор", "Wallpaper changed; retry automatic colors")
                else if (code === 3) msg = I18n.t("Matugen не смог создать палитру", "Matugen could not generate a palette")
                else if (code === 4) msg = I18n.t("Некорректная палитра Matugen", "Invalid Matugen palette")
                else if (code === 5) msg = I18n.t("Не удалось сохранить палитру", "Could not save palette")
                else msg = I18n.t("Ошибка применения (код ", "Could not apply (code ") + code + ")"
                root.themeApplyMessage = msg
            }
            root.themeApplyBusy = false
            themeStatusTimer.restart()
            if (root.activeColorPreset === "wallpaper")
                themeWallpaperReadProc.running = true
            else
                root.themeWallpaperPath = ""
        }
    }
    // Cheap identity probes only while the automatic scheme is active.
    // Matugen is invoked only on a real image/mode/palette change, never
    // concurrently with manual selection or Theme Studio.
    Timer {
        interval: 5000
        repeat: true
        running: root.activeColorPreset === "wallpaper"
        onTriggered: {
            if (root.themeApplyBusy || root.studioPending || root.settingsBusy || wallpaperProbe.running
                    || Date.now() < root.wallpaperRetryAfter) return
            wallpaperProbe.mode = root.colorMode
            wallpaperProbe.output = root.wallpaperOutput
            wallpaperProbe.running = true
        }
    }
    Process {
        id: wallpaperProbe
        property string mode: "dark"
        property string output: ""
        // This read-only path uses only the standard library, unlike generation.
        command: ["python3", "-S", root.repoDir + "/tools/matugen-palette.py", "--wallpaper", "--probe",
                  "--mode", mode, "--config-dir", root.configDir, "--output", output,
                  "--waypaper-config", root.configHome + "/waypaper/config.ini"]
        running: false
        onExited: (code, status) => {
            if (code === 10 && root.activeColorPreset === "wallpaper" && root.colorMode === mode
                    && root.wallpaperOutput === output && !root.themeApplyBusy && !root.studioPending && !root.settingsBusy)
                root.applyColorPreset(root.colorPresetById("wallpaper"), mode, true)
        }
    }
    Process {
        id: themeWallpaperReadProc
        command: ["cat", root.configDir + "/.last-wallpaper-path"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.themeWallpaperPath = root.activeColorPreset === "wallpaper" ? (this.text || "").trim() : ""
            }
        }
    }
    Timer {
        id: themeStatusTimer
        interval: 5000
        repeat: false
        onTriggered: {
            if (root.themeApplyBusy) return
            root.themeApplyStatus = ""
            root.themeApplyMessage = ""
        }
    }
    FileView {
        id: colorPresetWriteView
        path: root.colorPresetsFile
        atomicWrites: true
        printErrors: false
    }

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
                // A local drag is cancelled before Escape dismisses the entire window.
                if (root.cancelPageInteraction()) {
                    event.accepted = true
                    return
                }
                if (root.currentPage === "studio" && Theme.studioDraft && !root.studioPending)
                    root.discardStudioPreview()
                else
                    root.visible = false
                event.accepted = true
                return
            }

            // Keep the existing Tab and Ctrl+Tab page routes. F6 moves
            // between the sidebar and the persistent toolbar without taking
            // native focus away from keyHandler.
            if (event.key === Qt.Key_F6) {
                if (!event.isAutoRepeat)
                    root.navZone = root.navZone === "toolbar" ? "sidebar" : "toolbar"
                event.accepted = true
                return
            }
            if (root.navZone === "toolbar" && event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) {
                const count = quickGrid.count + 2 // language, close
                if (event.key === Qt.Key_Left || event.key === Qt.Key_Right)
                    root.shortcutIndex = (root.shortcutIndex + (event.key === Qt.Key_Left ? -1 : 1) + count) % count
                else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up)
                    root.navZone = "sidebar"
                else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                    if (!event.isAutoRepeat) {
                        if (root.shortcutIndex < quickGrid.count) quickGrid.itemAt(root.shortcutIndex).activate()
                        else if (root.shortcutIndex === quickGrid.count) I18n.select(I18n.language === "ru" ? "en" : "ru")
                        else root.visible = false
                    }
                } else return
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

            var count = root.gridNavigation?.count ?? 0
            if (count <= 0) {
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) { root.navZone = "sidebar"; event.accepted = true }
                return
            }

            if (root.gridNavigation) {
                const key = event.key
                if (key === Qt.Key_Minus || key === Qt.Key_Plus || key === Qt.Key_Equal) {
                    const item = root.gridNavigation.itemAt(root.contentFocusIndex)
                    if (item?.enabled && typeof item.adjustStep === "function") {
                        item.adjustStep(key === Qt.Key_Minus ? -1 : 1)
                        event.accepted = true
                        return
                    }
                }
                const direction = key === Qt.Key_Left || key === Qt.Key_H ? "left"
                    : key === Qt.Key_Right || key === Qt.Key_L ? "right"
                    : key === Qt.Key_Up || key === Qt.Key_K ? "up"
                    : key === Qt.Key_Down || key === Qt.Key_J ? "down" : ""
                if (direction) {
                    root.gridNavigation.move(direction)
                    event.accepted = true
                    return
                }
            }

            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (!event.isAutoRepeat) root.activateFocused()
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

    MouseArea { anchors.fill: parent; onClicked: root.dismissTopLayer() }

    GlassSurface {
        id: panel
        readingSurface: true
        materialKind: "panel"
        compositorGlass: root.useGlassLayer
        // A page or output resize can reduce travel after the last pointer event.
        readonly property real travelX: Math.max(0, parent.width - width)
        readonly property real travelY: Math.max(0, parent.height - height)
        function boundedPosition(travel, offset) {
            return Math.max(0, Math.min(Math.floor(travel), Math.round(travel / 2 + offset)))
        }
        x: boundedPosition(travelX, root.panelOffsetX)
        y: boundedPosition(travelY, root.panelOffsetY
            + (nativeBackdrop.requested ? (1 - presentationProgress) * 10 * Theme.motionIntensity : 0))
        width: Math.min(860, parent.width - 40)
        height: Math.min(640, parent.height - 40,
                         Math.max(contentRow.implicitHeight, root.sidebarMinHeight - 24) + 24)
        radius: Theme.popupRadius
        base: Theme.glassPanel
        edge: Theme.glassBorderStrong
        borderWidth: 1
        highlight: true
        property real presentationProgress: root.visible ? 1 : 0
        // The native layer has no opacity control. Translate the optical
        // plate and fade its content separately; its rounded radius stays fixed.
        opacity: root.useGlassLayer ? 1 : presentationProgress
        contentOpacity: root.useGlassLayer ? presentationProgress : 1
        scale: nativeBackdrop.requested || root.visible ? 1 : Theme.materialMotion ? 0.91 : 0.97
        animateColor: true
        sheen: true
        sheenActive: root.visible
        sheenOpacity: 0.55

        Behavior on presentationProgress { NumberAnimation { duration: Theme.motionFeedback } }
        Behavior on scale { enabled: !nativeBackdrop.requested && Theme.motionEnabled && root.visible; SpringAnimation { spring: Theme.materialMotion ? 5 : 4; damping: Theme.materialMotion ? 0.46 : 0.35; epsilon: 0.0005 } }

        // GlassSurface owns the complete reading tint; no second opaque
        // rectangle may cover its optical shoulder or compositor backdrop.

        MouseArea { anchors.fill: parent; onClicked: {} }

        MouseArea {
            id: panelDragArea
            enabled: !root.inlineDialogOpen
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
                // Transform once, before either binding can move the drag area.
                // Publishing even one out-of-bounds position retires the backing.
                const p = mapToItem(root.contentItem, mouse.x, mouse.y)
                const x = Math.max(0, Math.min(panel.travelX, p.x - pressX))
                const y = Math.max(0, Math.min(panel.travelY, p.y - pressY))
                root.panelOffsetX = x - panel.travelX / 2
                root.panelOffsetY = y - panel.travelY / 2
            }
            onDoubleClicked: { root.panelOffsetX = 0; root.panelOffsetY = 0 }
            z: 2
        }

        RowLayout {
            id: contentRow
            enabled: !root.inlineDialogOpen
            // z is scoped to siblings. Place the whole content above the
            // drag strip: a high z on a nested header cannot beat its sibling.
            // Non-interactive title/padding still lets the drag area receive input.
            z: 3
            anchors.fill: parent
            anchors.margins: 12
            spacing: 12
            Rectangle {
                id: sidebarRect
                Layout.preferredWidth: Math.min(Math.round(206 + 130 * Math.max(0, FontConfig.scale - 1)), Math.round(panel.width * 0.34))
                Layout.fillHeight: true
                radius: CCDesign.groupRadius
                color: Theme.glassCard
                border.color: Theme.glassBorder
                border.width: CCDesign.compact ? 1 : 0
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
                        text: I18n.settingsTitle
                        color: root.labelInk
                        font.family: FontConfig.family
                        font.pixelSize: Math.round(16 * FontConfig.scale)
                        font.bold: true
                        leftPadding: 6
                        topPadding: 4
                        bottomPadding: 4
                    }

                    Rectangle { width: parent.width; height: 1; color: "transparent" }

                    // Поиск по настройкам: фильтрует индекс и открывает нужную страницу.
                    Rectangle {
                        id: searchBox
                        width: parent.width
                        height: Math.max(34, Math.round(31 * FontConfig.scale))
                        radius: CCDesign.rowRadius
                        color: searchInput.activeFocus ? Theme.chipFillHover : Theme.chipFill
                        border.color: searchInput.activeFocus ? Theme.accent : (Theme.glassEnabled ? Theme.glassBorder : Theme.chipFillHover)
                        border.width: searchInput.activeFocus ? 2 : 1
                        readonly property color ink: Theme.glassEnabled ? root.labelInk
                            : Theme.readableInk(root.labelInk, color)
                        readonly property color hintInk: Theme.glassEnabled ? root.detailInk
                            : Theme.readableInk(root.detailInk, color)
                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: "󰍉"
                                color: searchInput.activeFocus && !Theme.glassEnabled ? Theme.readableInk(Theme.accent, searchBox.color) : searchBox.hintInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((13) * FontConfig.scale)
                            }

                            TextInput {
                                id: searchInput
                                Layout.alignment: Qt.AlignVCenter
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                color: searchBox.ink
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.accentInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round((11) * FontConfig.scale)
                                Accessible.name: I18n.t("Поиск настроек", "Search settings")
                                clip: true
                                selectByMouse: true
                                onTextEdited: root.searchQuery = text
                                onActiveFocusChanged: root.searchFocused = activeFocus
                                Keys.onPressed: (event) => {
                                    if (event.key === Qt.Key_Escape) {
                                        if (!root.cancelPageInteraction()) {
                                            if (text !== "") { text = ""; root.searchQuery = "" }
                                            else keyHandler.forceActiveFocus(Qt.ShortcutFocusReason)
                                        }
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_Down && root.searchResults.length > 0) {
                                        root.searchCursor = (root.searchCursor + 1) % root.searchResults.length
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_Up && root.searchResults.length > 0) {
                                        root.searchCursor = (root.searchCursor - 1 + root.searchResults.length) % root.searchResults.length
                                        event.accepted = true
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        if (root.searchResults.length > 0)
                                            root.gotoSearchResult(root.searchResults[root.searchCursor].page)
                                        event.accepted = true
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    elide: Text.ElideRight
                                    visible: searchInput.text === ""
                                    text: I18n.t("Поиск настроек", "Search settings")
                                    color: searchBox.hintInk
                                    font.family: FontConfig.family
                                    font.pixelSize: Math.round((11) * FontConfig.scale)
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                visible: searchInput.text !== ""
                                text: "󰅖"
                                Accessible.role: Accessible.Button
                                Accessible.name: I18n.t("Очистить поиск", "Clear search")
                                Accessible.onPressAction: { searchInput.text = ""; root.searchQuery = "" }
                                color: clearSearchArea.containsMouse && !Theme.glassEnabled ? Theme.readableInk(Theme.red, searchBox.color) : searchBox.hintInk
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
                        property bool revealActivePending: false
                        Connections {
                            target: FontConfig
                            function onScaleChanged() {
                                if (root.searchQuery !== "") {
                                    Qt.callLater(navFlick.ensureSearchVisible)
                                } else {
                                    navFlick.revealActivePending = true
                                    revealTimeout.restart()
                                    Qt.callLater(navFlick.ensureActiveVisible)
                                }
                            }
                        }
                        Timer {
                            id: revealTimeout
                            interval: 250
                            onTriggered: {
                                const pending = navFlick.revealActivePending
                                navFlick.revealingGroup = ""
                                navFlick.revealActivePending = false
                                // A still-expanding earlier section can also move the
                                // selected row after navigation. Reveal the final child.
                                if (pending) navFlick.ensureActiveVisible()
                            }
                        }
                        onContentHeightChanged: {
                            if (root.searchQuery) Qt.callLater(ensureSearchVisible)
                            if (root.searchQuery === "") {
                                if (revealActivePending) Qt.callLater(ensureActiveVisible)
                                else if (revealingGroup) ensureActiveVisible(revealingGroup)
                            }
                        }
                        onMovementStarted: { revealingGroup = ""; revealActivePending = false }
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
                            function onCurrentPageChanged() {
                                navFlick.revealActivePending = true
                                revealTimeout.restart()
                                Qt.callLater(navFlick.ensureActiveVisible)
                            }
                            function onSearchCursorChanged() { Qt.callLater(navFlick.ensureSearchVisible) }
                            function onSearchQueryChanged() {
                                navFlick.revealingGroup = ""
                                navFlick.revealActivePending = false
                                navFlick.contentY = 0
                                if (root.searchQuery === "") Qt.callLater(navFlick.ensureActiveVisible)
                            }
                        }

                        function ensureSearchVisible() {
                            if (!root.searchQuery) return
                            searchCol.forceLayout()
                            const item = searchRows.itemAt(root.searchCursor)
                            if (!item) return
                            const top = item.y
                            const bottom = top + item.height
                            if (top < contentY) contentY = top
                            else if (bottom > contentY + height) contentY = Math.min(top, bottom - height)
                        }

                        // One persistent marker follows selection across expanding groups.
                        Rectangle {
                            readonly property var selectedRow: {
                                const rows = root.menuRows
                                const index = rows.findIndex(row => row.group
                                    ? !root.expanded[row.id] && row.id === root.sectionId
                                    : row.id === root.currentPage)
                                return index >= 0 && index < navRows.count ? navRows.itemAt(index) : null
                            }
                            visible: navCol.visible && !!selectedRow && selectedRow.height > 0
                            z: 1
                            x: 0
                            width: Theme.materialActive ? 4 : 3
                            height: Math.round(root.menuHeight * 0.55)
                            radius: width / 2
                            y: selectedRow ? selectedRow.y + (selectedRow.height - height) / 2 : 0
                            color: Theme.accent
                            Behavior on y {
                                enabled: root.visible && navCol.visible && Theme.motionEnabled
                                NumberAnimation {
                                    duration: Theme.materialMotion ? Theme.materialSpatial : Theme.motionEnter
                                    easing.type: Theme.materialMotion ? Easing.OutExpo : Easing.OutCubic
                                }
                            }
                        }

                        Column {
                            id: navCol
                            width: parent.width
                            spacing: 0
                            visible: root.searchQuery === ""

                            Repeater {
                                id: navRows
                                model: root.pagesInitialized ? root.menuRows : []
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
                                        enabled: root.visible && Theme.motionEnabled && navCol.visible
                                        NumberAnimation {
                                            duration: menuRow.open ? Theme.motionEnter : Theme.motionExit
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
                                        id: navSurface
                                        // Keep glyphs at full size while the row unfolds.
                                        x: 0
                                        y: 1 + (menuRow.height - root.menuHeight) * 0.5
                                        width: parent.width - x
                                        height: root.menuHeight - 2
                                        radius: Theme.materialActive ? height / 2 : CCDesign.rowRadius
                                        color: menuRow.active ? (Theme.materialActive ? Theme.primaryContainer
                                            : Theme.glassEnabled ? Theme.tileSelectedFill
                                            : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22))
                                            : sideMouse.containsMouse ? Theme.chipFillHover : "transparent"
                                        Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                                        MaterialPress {
                                            surface: navSurface
                                            input: sideMouse
                                            ink: menuRow.active ? Theme.containerInk : Theme.fg
                                        }
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: menuRow.childRow ? 28 : 10
                                            anchors.rightMargin: 10
                                            spacing: 8
                                            Text {
                                                Layout.preferredWidth: 18
                                                horizontalAlignment: Text.AlignHCenter
                                                text: menuRow.modelData.icon
                                                color: menuRow.active ? (Theme.materialActive ? Theme.containerInk : Theme.glassEnabled ? Theme.tileSelectedInk : Theme.accent) : root.labelInk
                                                font.family: FontConfig.family
                                                font.pixelSize: Math.round((menuRow.childRow ? 14 : 17) * FontConfig.scale)
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: menuRow.modelData.title
                                                color: menuRow.active && Theme.materialActive ? Theme.containerInk
                                                    : menuRow.active && Theme.glassEnabled ? Theme.tileSelectedInk
                                                    : menuRow.active || sideMouse.containsMouse ? root.labelInk : root.detailInk
                                                font.family: FontConfig.family
                                                font.pixelSize: menuRow.childRow ? Math.round(12 * FontConfig.scale) : CCDesign.labelSize
                                                font.bold: menuRow.active || !!menuRow.modelData.group
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 2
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
                            onPositioningComplete: if (visible) Qt.callLater(navFlick.ensureSearchVisible)
                            width: parent.width
                            spacing: 6
                            visible: root.searchQuery !== ""

                            Text {
                                width: parent.width
                                leftPadding: 6
                                rightPadding: 4
                                topPadding: 8
                                bottomPadding: 4
                                wrapMode: Text.Wrap
                                text: root.searchResults.length === 0
                                    ? I18n.t("Ничего не найдено. Попробуйте другое слово.", "No results. Try another word.")
                                    : (I18n.t("Найдено: ", "Results: ") + root.searchResults.length)
                                color: root.detailInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                            }

                            Repeater {
                                id: searchRows
                                model: root.searchResults
                                delegate: CCSearchResult {
                                    required property var modelData
                                    required property int index
                                    width: searchCol.width
                                    title: modelData.label
                                    detail: root.labelForPage(modelData.page)
                                    selected: index === root.searchCursor
                                    onPointed: root.searchCursor = index
                                    onActivated: root.gotoSearchResult(modelData.page)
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
                        width: parent.width
                        spacing: 8

                        Column {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 1
                            Text {
                                width: parent.width
                                visible: !!root.sectionEntry.section
                                text: root.sectionEntry.section || ""
                                color: root.detailInk
                                font.family: FontConfig.family
                                font.pixelSize: Math.round(10 * FontConfig.scale)
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                text: root.currentEntry.label
                                Accessible.name: root.labelForPage(root.currentPage)
                                elide: Text.ElideRight
                                color: root.labelInk
                                font.family: FontConfig.family
                                font.pixelSize: CCDesign.titleSize
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: Math.round(14 * FontConfig.scale)
                                font.bold: true
                            }
                        }

                        CCSectionTabs {
                            keyboardFocused: root.navZone === "toolbar" && root.shortcutIndex === quickGrid.count
                            Layout.preferredWidth: Math.round(92 * FontConfig.scale)
                            Accessible.name: I18n.t("Язык интерфейса", "Interface language")
                            tabs: [{ id: "ru", label: "RU" }, { id: "en", label: "EN" }]
                            current: I18n.language
                            onSelected: id => I18n.select(id)
                        }

                        Rectangle {
                            implicitWidth: Math.max(34, Math.round(28 * FontConfig.scale))
                            implicitHeight: implicitWidth
                            radius: Theme.materialActive ? height / 2 : CCDesign.rowRadius
                            Accessible.role: Accessible.Button
                            Accessible.name: I18n.t("Закрыть настройки", "Close settings")
                            id: closeButton
                            Accessible.onPressAction: root.visible = false
                            color: closeArea.containsMouse
                                ? (Theme.glassEnabled ? Theme.glassTint(Theme.red, 0.52) : Theme.red)
                                : "transparent"
                            border.color: root.labelInk
                            border.width: root.navZone === "toolbar" && root.shortcutIndex === quickGrid.count + 1 ? Theme.focusWidth : 0
                            Behavior on color { ColorAnimation { duration: Theme.motionFeedback } }
                            Text {
                                anchors.centerIn: parent
                                text: "󰅖"
                                color: Theme.glassEnabled ? (closeArea.containsMouse ? Theme.accentInk : root.detailInk)
                                    : closeArea.containsMouse ? Theme.readableInk(Theme.accentInk, closeButton.color) : root.labelInk
                                font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale)}
                            MouseArea {
                                id: closeArea
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.visible = false
                            }
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: CCDesign.compact ? CCDesign.rule : "transparent" }

                    Rectangle {
                        width: parent.width
                        height: quickGrid.implicitHeight
                        color: Theme.tileFill(false, false)
                        radius: CCDesign.rowRadius
                        border.color: CCDesign.rule
                        border.width: Theme.materialActive ? 0 : 1

                        CCTileGrid {
                            id: quickGrid
                            anchors.top: parent.top
                            width: parent.width
                            minTileWidth: 64
                            tileHeight: Math.max(CCDesign.compact ? 34 : 40, Math.ceil(27 * FontConfig.scale))
                            spacing: 0
                            maxColumns: 5
                            model: ["wifi", "bt", "dnd", "mic", "profile"]
                            tileDelegate: CCQuickToggle {
                                required property int index
                                divided: index > 0
                                keyboardFocused: root.navZone === "toolbar" && root.shortcutIndex === index
                                required property string modelData
                                Layout.preferredWidth: quickGrid.tileWidth
                                Layout.preferredHeight: quickGrid.tileHeight
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.fillHeight: true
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
                                    if (!PowerProfileService.available) return I18n.t("Пит.", "Pwr")
                                    return PowerProfileService.current === "performance" ? I18n.t("Произв.", "Perf.") : (PowerProfileService.current === "power-saver" ? I18n.t("Эконом.", "Saver") : I18n.t("Бал.", "Bal."))
                                }
                                fullLabel: {
                                    if (modelData === "wifi") return "Wi-Fi"
                                    if (modelData === "bt") return "Bluetooth"
                                    if (modelData === "dnd") return I18n.t("Не беспокоить", "Do not disturb")
                                    if (modelData === "mic") return I18n.t("Микрофон", "Microphone")
                                    return I18n.t("Профиль питания", "Power profile") + ": " + (!PowerProfileService.available
                                        ? I18n.t("Недоступен", "Unavailable")
                                        : PowerProfileService.current === "performance" ? I18n.t("Производительность", "Performance")
                                        : PowerProfileService.current === "power-saver" ? I18n.t("Экономия", "Power saver")
                                        : I18n.t("Сбалансированный", "Balanced"))
                                }
                                checkable: modelData !== "profile"
                                enabled: modelData !== "mic" || !!root.sourceAudio
                                opacity: enabled ? 1 : Theme.disabledOpacity
                                active: {
                                    if (modelData === "wifi") return root.netWifiEnabled
                                    if (modelData === "bt") return BluetoothService.powered
                                    if (modelData === "dnd") return NotificationService.dnd
                                    if (modelData === "mic") return !!root.sourceAudio && !root.sourceAudio.muted
                                    return PowerProfileService.available && PowerProfileService.current === "performance"
                                }
                                onClicked: {
                                    if (modelData === "wifi") root.toggleWifiRadio()
                                    else if (modelData === "bt") BluetoothService.togglePower()
                                    else if (modelData === "dnd") NotificationService.toggleDnd()
                                    else if (modelData === "mic") {
                                        if (root.sourceAudio) root.sourceAudio.muted = !root.sourceAudio.muted
                                    } else if (modelData === "profile") {
                                        if (!PowerProfileService.available) { root.selectPage("power"); return }
                                        let ps = PowerProfileService.profiles && PowerProfileService.profiles.length > 0 ? PowerProfileService.profiles : ["power-saver", "balanced", "performance"]
                                        let idx = ps.indexOf(PowerProfileService.current)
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
                        Behavior on height { enabled: root.visible && Theme.motionEnabled; NumberAnimation { duration: Theme.motionLayout; easing.type: Easing.OutCubic } }
                        Repeater {
                            id: pageRepeater
                            // Localized labels change with I18n. Keep the loaded pages and scroll offsets.
                            model: root.pagesInitialized ? root.pages.length : 0
                            delegate: CCPageLoader {
                                required property int index
                                controller: root
                                pageId: root.pages[index].id
                                pageUrl: Qt.resolvedUrl("controlcenter/" + root.pages[index].file)
                            }
                        }
                    }

                    Text {
                        id: escHint
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 9
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: (width >= 490 * FontConfig.scale ? I18n.t("F6 — панель     ", "F6 — toolbar     ") : "") + (root.sectionTabs.length > 1 ? I18n.t("Ctrl+Tab — сменить подпункт     ", "Ctrl+Tab — next item     ") : "") + (root.currentPage === "studio" && Theme.studioDraft && !root.studioPending
                            ? I18n.t("Esc — отменить предпросмотр", "Esc — cancel preview")
                            : I18n.t("Esc — закрыть", "Esc — close"))
                        color: root.detailInk
                        font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                }
            }
        }

        // Keep the dialog separate from busy page content, including in Glass.
        Rectangle {
            anchors.fill: parent
            z: 9
            radius: panel.radius
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.62)
            visible: root.inlineDialogOpen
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
                width: Math.max(1, Math.min(420 * Theme.popupWidthScale, parent.width - 48))
                height: Math.max(1, Math.min(parent.height - 24, dialogCol.contentHeight + 2 * Theme.popupInset))
                radius: Theme.popupRadius
                base: Theme.glassPanelStrong
                materialKind: "panel"
                readingSurface: true
                edge: Theme.glassBorderStrong
                borderWidth: 1
                highlight: true

                MouseArea { anchors.fill: parent; onClicked: {} }

                DialogBody {
                    id: dialogCol
                    onDismissRequested: root.closeWifiDialog()

                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Text {
                            text: root.wifiDialogMode === "hidden" ? "󰖩" : "󰤨"
                            color: Theme.glassPanelAccentInk
                            font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                        Text {
                            Layout.fillWidth: true
                            text: root.wifiDialogMode === "hidden" ? I18n.t("Скрытая сеть", "Hidden network") : I18n.t("Подключение к сети", "Join network")
                            wrapMode: Text.Wrap
                            color: Theme.glassPanelInk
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
                            color: Theme.glassPanelMutedInk
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        Rectangle {
                            width: parent.width
                            height: 38
                            radius: 10
                            color: Theme.chipFill
                            border.color: hiddenSsidField.activeFocus ? Theme.accent : Theme.chipFillHover
                            border.width: hiddenSsidField.activeFocus ? 2 : 1
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                            TextField {
                                id: hiddenSsidField
                                KeyNavigation.tab: passwordField
                                KeyNavigation.backtab: submitNetBtn
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                enabled: !root.wifiDialogBusy
                                placeholderText: I18n.t("Например, HomeWiFi", "e.g. HomeWiFi")
                                placeholderTextColor: Theme.fgMuted
                                color: Theme.glassPanelInk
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
                            color: Theme.glassPanelMutedInk
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        Rectangle {
                            width: parent.width
                            height: 38
                            radius: 10
                            color: Theme.chipFill
                            border.color: passwordField.activeFocus ? Theme.accent : Theme.chipFillHover
                            border.width: passwordField.activeFocus ? 2 : 1
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                            TextField {
                                id: passwordField
                                KeyNavigation.tab: cancelNetBtn
                                KeyNavigation.backtab: root.wifiDialogMode === "hidden" ? hiddenSsidField : submitNetBtn
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                enabled: !root.wifiDialogBusy
                                echoMode: TextInput.Password
                                placeholderText: root.wifiDialogMode === "hidden" ? I18n.t("Необязательно", "Optional") : I18n.t("Введите пароль", "Enter the password")
                                placeholderTextColor: Theme.fgMuted
                                color: Theme.glassPanelInk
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
                        Item { Layout.fillWidth: true }
                        DialogAction {
                            id: cancelNetBtn
                            objectName: "wifiCancel"
                            enabled: !root.wifiDialogBusy
                            text: I18n.t("Отмена", "Cancel")
                            KeyNavigation.tab: submitNetBtn
                            KeyNavigation.backtab: passwordField
                            onClicked: root.closeWifiDialog()
                        }
                        DialogAction {
                            id: submitNetBtn
                            objectName: "wifiConnect"
                            primary: true
                            enabled: !root.wifiDialogBusy
                            text: root.wifiDialogBusy ? I18n.t("Подключение…", "Connecting…") : I18n.t("Подключиться", "Connect")
                            KeyNavigation.tab: root.wifiDialogMode === "hidden" ? hiddenSsidField : passwordField
                            KeyNavigation.backtab: cancelNetBtn
                            onClicked: root.submitWifiDialog()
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
                    // Destructive reset must be an explicit selection, not the first Enter.
                    Qt.callLater(() => { if (root.settingsDialogMode === "reset" && !root.settingsBusy) cancelSettingsBtn.forceActiveFocus() })
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.closeSettingsDialog()
            }

            GlassSurface {
                id: settingsDialogCard
                anchors.centerIn: parent
                width: Math.max(1, Math.min(460 * Theme.popupWidthScale, parent.width - 48))
                height: Math.max(1, Math.min(parent.height - 24, settingsDialogCol.contentHeight + 2 * Theme.popupInset))
                radius: Theme.popupRadius
                base: Theme.glassPanelStrong
                materialKind: "panel"
                readingSurface: true
                edge: Theme.glassBorderStrong
                borderWidth: 1
                highlight: true

                MouseArea { anchors.fill: parent; onClicked: {} }

                DialogBody {
                    id: settingsDialogCol
                    onDismissRequested: root.closeSettingsDialog()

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
                            wrapMode: Text.Wrap
                            color: Theme.glassPanelInk
                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true
                        }
                    }

                    Text {
                        width: parent.width
                        visible: root.settingsDialogMode === "reset"
                        text: I18n.t("Вернуть оформление, панель, док, виджеты и цвета к значениям по умолчанию? Текущие настройки будут заменены.", "Restore the default appearance, bar, dock, widgets and colors? This replaces your settings.")
                        color: Theme.glassPanelMutedInk
                        font.family: FontConfig.family; font.pixelSize: Math.round((11) * FontConfig.scale)
                        wrapMode: Text.WordWrap
                    }

                    Column {
                        width: parent.width
                        spacing: 4
                        visible: root.settingsDialogMode === "import"

                        Text {
                            text: I18n.t("Путь к файлу резервной копии (.json)", "Backup file path (.json)")
                            color: Theme.glassPanelMutedInk
                            font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                        Rectangle {
                            width: parent.width
                            height: 38
                            radius: 10
                            color: Theme.chipFill
                            border.color: importPathField.activeFocus ? Theme.accent : Theme.chipFillHover
                            border.width: importPathField.activeFocus ? 2 : 1
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                            TextField {
                                id: importPathField
                                KeyNavigation.tab: cancelSettingsBtn
                                KeyNavigation.backtab: confirmSettingsBtn
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                enabled: !root.settingsBusy
                                text: root.settingsImportPath
                                placeholderText: I18n.t("Например, ~/fenestra-backup.json", "e.g. ~/fenestra-backup.json")
                                placeholderTextColor: Theme.fgMuted
                                color: Theme.glassPanelInk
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
                            color: Theme.glassPanelMutedInk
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
                        Item { Layout.fillWidth: true }
                        DialogAction {
                            id: cancelSettingsBtn
                            objectName: "settingsCancel"
                            enabled: !root.settingsBusy
                            text: I18n.t("Отмена", "Cancel")
                            KeyNavigation.tab: confirmSettingsBtn
                            KeyNavigation.backtab: root.settingsDialogMode === "reset" ? confirmSettingsBtn : importPathField
                            onClicked: root.closeSettingsDialog()
                        }
                        DialogAction {
                            id: confirmSettingsBtn
                            objectName: "settingsConfirm"
                            primary: true
                            danger: root.settingsDialogMode === "reset"
                            enabled: !root.settingsBusy
                            text: root.settingsDialogMode === "reset"
                                ? (root.settingsBusy ? I18n.t("Сброс…", "Resetting…") : I18n.t("Сбросить", "Reset"))
                                : (root.settingsBusy ? I18n.t("Импорт…", "Importing…") : I18n.t("Импортировать", "Import"))
                            KeyNavigation.tab: root.settingsDialogMode === "reset" ? cancelSettingsBtn : importPathField
                            KeyNavigation.backtab: cancelSettingsBtn
                            onClicked: root.confirmSettingsDialog()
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
                width: Math.max(1, Math.min(420 * Theme.popupWidthScale, parent.width - 48))
                height: Math.max(1, Math.min(parent.height - 24, notifSchedCol.contentHeight + 2 * Theme.popupInset))
                radius: Theme.popupRadius
                base: Theme.glassPanelStrong
                materialKind: "panel"
                readingSurface: true
                edge: Theme.glassBorderStrong
                borderWidth: 1
                highlight: true

                MouseArea { anchors.fill: parent; onClicked: {} }

                DialogBody {
                    id: notifSchedCol
                    onDismissRequested: root.closeNotifScheduleDialog()

                    RowLayout {
                        width: parent.width
                        spacing: 8
                        Text {
                            text: "󰅐"
                            color: Theme.glassPanelAccentInk
                            font.family: FontConfig.family; font.pixelSize: Math.round((18) * FontConfig.scale)}
                        Text {
                            Layout.fillWidth: true
                            text: I18n.t("Расписание DND", "DND schedule")
                            wrapMode: Text.Wrap
                            color: Theme.glassPanelInk
                            font.family: FontConfig.family; font.pixelSize: Math.round((14) * FontConfig.scale); font.bold: true
                        }
                    }

                    Text {
                        width: parent.width
                        text: I18n.t("Время начала и конца в формате ЧЧ:ММ. Если конец раньше начала, интервал переходит через полночь.", "Enter start and end times in HH:MM format. An earlier end time means the schedule crosses midnight.")
                        color: Theme.glassPanelMutedInk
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
                                color: Theme.glassPanelMutedInk
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                            Rectangle {
                                width: parent.width
                                height: 38
                                radius: 10
                                color: Theme.chipFill
                                border.color: notifStartField.activeFocus ? Theme.accent : Theme.chipFillHover
                                border.width: notifStartField.activeFocus ? 2 : 1
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                TextField {
                                    id: notifStartField
                                    KeyNavigation.tab: notifEndField
                                    KeyNavigation.backtab: saveNotifSchedBtn
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    placeholderText: "22:00"
                                    placeholderTextColor: Theme.fgMuted
                                    color: Theme.glassPanelInk
                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                    background: null
                                    selectByMouse: true
                                    onTextEdited: root.notifScheduleStartEdit = text
                                    onAccepted: root.confirmNotifScheduleDialog()
                                    Keys.onPressed: (event) => {
                                        if (event.key === Qt.Key_Escape) { root.closeNotifScheduleDialog(); event.accepted = true }
                                    }
                                }
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                text: I18n.t("Конец", "End")
                                color: Theme.glassPanelMutedInk
                                font.family: FontConfig.family; font.pixelSize: Math.round((10) * FontConfig.scale)}
                            Rectangle {
                                width: parent.width
                                height: 38
                                radius: 10
                                color: Theme.chipFill
                                border.color: notifEndField.activeFocus ? Theme.accent : Theme.chipFillHover
                                border.width: notifEndField.activeFocus ? 2 : 1
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFeedback } }

                                TextField {
                                    id: notifEndField
                                    KeyNavigation.tab: cancelNotifSchedBtn
                                    KeyNavigation.backtab: notifStartField
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    placeholderText: "08:00"
                                    placeholderTextColor: Theme.fgMuted
                                    color: Theme.glassPanelInk
                                    font.family: FontConfig.family; font.pixelSize: Math.round((12) * FontConfig.scale)
                                    background: null
                                    selectByMouse: true
                                    onTextEdited: root.notifScheduleEndEdit = text
                                    onAccepted: root.confirmNotifScheduleDialog()
                                    Keys.onPressed: (event) => {
                                        if (event.key === Qt.Key_Escape) { root.closeNotifScheduleDialog(); event.accepted = true }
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
                        Item { Layout.fillWidth: true }
                        DialogAction {
                            id: cancelNotifSchedBtn
                            objectName: "scheduleCancel"
                            text: I18n.t("Отмена", "Cancel")
                            KeyNavigation.tab: saveNotifSchedBtn
                            KeyNavigation.backtab: notifEndField
                            onClicked: root.closeNotifScheduleDialog()
                        }
                        DialogAction {
                            id: saveNotifSchedBtn
                            objectName: "scheduleSave"
                            primary: true
                            text: I18n.t("Сохранить", "Save")
                            KeyNavigation.tab: notifStartField
                            KeyNavigation.backtab: cancelNotifSchedBtn
                            onClicked: root.confirmNotifScheduleDialog()
                        }
                    }
                }
            }
        }
    }
}
