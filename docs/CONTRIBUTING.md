# Contributing / development notes

← [Back to README](../README.md)

## Repository layout

Вся оболочка лежит в `shell/` (это и есть Quickshell-конфиг, его линкует `install.sh`). Пути ниже — относительно `shell/`.

- `shell.qml` — main shell entrypoint (bar, popups, windows wiring, IPC handlers)
- `ControlCenter.qml`, `*Popup.qml`, `*Module.qml` — UI components/modules
- `controlcenter/CC*Page.qml` + `CCTile.qml`, `CCTileGrid.qml` — страницы и плитки центра управления
- `widgets/` — настольные виджеты (часы, статистика) и их панели
- `GlassSurface.qml`, `StatusMessage.qml`, `I18n.qml` — общие поверхности, пустые состояния/ошибки и локализация
- `Theme.qml`, `BarConfig.qml`, `DockConfig.qml`, `WidgetConfig.qml`, `CompositorService.qml`, `NotificationService.qml`, `ScreenshotService.qml`, `Dependencies.qml` — singletons/services
- `ConfigGuard.qml` — проверка конфигов при старте, бэкапы `.bak` и одно уведомление о проблемах
- `greeter/` — greetd greeter (`shell.qml`, `launch.sh`, `deploy.sh`, polkit rule)
- `shell/tools/settings-backup.py` — экспорт/импорт/сброс настроек (вызывается из Control Center)
- `install.sh` — dependency/config/greeter installer
- `docs/screenshots/` — скриншоты трёх стилей интерфейса
- Defaults in repo: `*.default.json`; runtime state/config/cache are created in XDG directories on first run

Desktop-facing components should consume `CompositorService`, not a compositor-specific socket, command or identifier format. Treat window IDs as opaque and handle disconnected/unsupported state. Use the current user’s HOME or XDG base directory when constructing paths; do not write an account name into a config or test fixture. See [compositor setup](COMPOSITORS.md).

## Добавление настроек и страниц Control Center

Порядок для новой настройки:

1. **Хранение.** Если настройка относится к сервису, создайте/расширьте singleton (например `FooConfig.qml`) с дефолтами в `foo-config.default.json` и полями `configVersion`, плюс runtime-файл `${XDG_CONFIG_HOME:-~/.config}/quickshell/foo-config.json` (не коммитится, см. `.gitignore`). Валидируйте значения при загрузке (clamp/сброс битых) и подключите `ConfigGuard.reportBroken(...)` / `reportSanitized(...)`, как в `BarConfig.qml` и `NotificationService.qml`. Зарегистрируйте singleton в `qmldir`.
2. **Сохранение.** Пишите JSON через `FileView`/временный `Process` (атомарно: временный файл + `mv`) и сохраняйте `watchChanges` для внешних правок. Не используйте внешние тени и постоянные таймеры: анимация только по событию, поверхности — через `GlassSurface`, цвета/шрифты/радиусы — из `Theme`, пустые состояния и ошибки — через `StatusMessage`.
3. **Страница ЦУ.** Добавьте `controlcenter/CCFooPage.qml` на `Item` с `property var cc: null`; внутри используйте `CCTile`/`CCTileGrid`, `GlassSurface`, `Theme` и существующие элементы. Добавьте в `ControlCenter.qml` → `pages` запись `{ id: "foo", file: "CCFooPage.qml", icon: "…", label: "…" }`. Загрузчик создаётся автоматически. Объявите у страницы свойство `gridNavigation` типа `CCGridNavigation`. В `groups` перечислите сетки и ряды кнопок в порядке отображения. Для нестандартной кнопки определите `activate()` и вызывайте его также при нажатии мышью. Доступ из IPC: `qs ipc call controlcenter open foo`. Если у страницы есть поименованные настройки, добавьте их в `ControlCenter.qml` → `searchIndex` (`{ page: "foo", label: "…", kw: "…" }`), чтобы они находились через поиск ЦУ.
   Переход, ввод и инициализацию `cc` берёт на себя `CCPageLoader`. Для отклика используйте `Theme.motionFeedback`, для появления и ухода — `motionEnter` и `motionExit`, для изменения геометрии — `motionLayout`. Пружины включайте только при `Theme.motionEnabled`.
   Для адаптивных сеток можно объявить `readonly property CCGridNavigation gridNavigation: CCGridNavigation { page: pageFoo; groups: [firstGrid, [switchControl], secondGrid] }`. Каждый элемент должен предоставлять `click()` или сигнал `clicked()`. Индекс фокуса соответствует порядку элементов по строкам. Для составной плитки используйте адаптер с `count`, `columns` и `itemAt(index)`, как на странице цветов.
4. **Тексты.** Пользовательские строки — на русском; даты/время и склонения — через `I18n`.
5. **Проверка.** `timeout 8 qs -p shell/shell.qml` (без QML-предупреждений), затем живой IPC-вызов и `git status`.
6. **Тесты.** `python3 -m unittest discover -s tests -v` (бэкапы настроек: экспорт, импорт, миграции, сброс). Запускаются в CI.

## Adding a module

1. Create a module component (usually `*Module.qml`) and expose a compact bar API (`implicitWidth/implicitHeight`, popup hooks/properties as needed).
2. Register it in `shell.qml` as a bar island/item with a `moduleId` and layout anchoring compatible with `BarConfig.visibleOrder(...)`.
3. Add module metadata/id to `BarConfig.qml` (`defaultModuleOrder`, `moduleMeta`, and any layout expectations).
4. If it needs Control Center controls, add a page/section in `ControlCenter.qml` and wire service/singleton state.
5. External commands проверяйте через `Dependencies` (`Dependencies.available("id")` / `Dependencies.has("cmd")`), а не отдельными `command -v` в каждом сервисе.
6. Run `qmllint` for touched QML files and verify in a running `qs` session.

## Original Niri showcase environment

- Quickshell: `0.3.2` (revision `9b0f339b19057f4731bf3b48293307d7ef241671`, AUR `quickshell-git`).
- Niri: `26.04` (`8ed0da4`).
- Wayland-композитор: Niri; проверено на экране 1920×1080, масштаб 1.
