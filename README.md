# Quickshell Config

A Quickshell-based desktop shell configuration (bar, launcher, popups, control center, theming, and optional greeter) built around a Wayland workflow with Niri integration.

## Features

- **Bar** with multiple styles: islands, dynamic island (centered, grows symmetrically with its content), monolithic (floating), and full-width (edge-to-edge), with animated transitions.
- **App launcher** with ranking/frecency (launcher-only usage history), keyboard navigation, and fast search: niri windows (focus on Enter), applications, calculator with percentages/functions, offline unit converter, and clipboard history (`cliphist`).
- **Control Center** (sidebar, per-module pages) for network, sound/media, notifications, bar, fonts (UI typeface), updates, colors, power, and general settings. The sidebar has a search box (`Ctrl+F`) that filters a curated settings index and jumps to the matching page (`qs ipc call controlcenter search <query>`). Toggle via IPC (`controlcenter toggle`).
- **Audio popup/page**: output/input control, device selection (PipeWire), and best-effort headphone battery indication (no synthetic values).
- **Network popup/page**: Wi-Fi/network status, scan/connect/disconnect, radio toggle (NetworkManager/`nmcli`).
- **Notifications**: popup and grouped history by application, “Очистить всё”, manual and scheduled DND (cross-midnight ranges), optional urgent notifications during DND, and per-application clearing.
- **Clipboard menu**: history via `cliphist` + `wl-clipboard`.
- **Calendar & weather**: month grid (Monday first) with month navigation and today highlight from the bar clock, plus brief weather from the existing weather source; weather popup with details and periodic refresh.
- **Media/MPRIS** integration (player info/controls) and Cava visualizer.
- **Theming**: Matugen-based palettes, automatic color selection theme (via `waypaper` config + `matugen image`), and custom presets.
- **Lock screen** based on `WlSessionLock` with clock/date, PAM password authentication, error feedback and per-output surfaces (works on multi-monitor setups); launched via IPC or power menu and controllable from `shell.qml`.
- **Optional greeter** for `greetd` (Quickshell UI launched through Niri).

## Repository layout

- `shell.qml` — main shell entrypoint (bar, popups, windows wiring, IPC handlers)
- `ControlCenter.qml`, `*Popup.qml`, `*Module.qml` — UI components/modules
- `controlcenter/CC*Page.qml` + `CCTile.qml`, `CCTileGrid.qml` — страницы и плитки центра управления
- `widgets/` — настольные виджеты (часы, статистика) и их панели
- `GlassSurface.qml`, `StatusMessage.qml`, `I18n.qml` — общие поверхности, пустые состояния/ошибки и локализация
- `Theme.qml`, `BarConfig.qml`, `DockConfig.qml`, `WidgetConfig.qml`, `NiriService.qml`, `NotificationService.qml`, `ScreenshotService.qml`, `Dependencies.qml` — singletons/services
- `ConfigGuard.qml` — проверка конфигов при старте, бэкапы `.bak` и одно уведомление о проблемах
- `greeter/` — greetd greeter (`shell.qml`, `launch.sh`, `deploy.sh`, polkit rule)
- `install.sh` — dependency/config/greeter installer
- `docs/screenshots/` — скриншоты трёх стилей интерфейса
- Defaults in repo: `*.default.json`; runtime state/config/cache are created in XDG directories on first run

## Dependencies

Dependencies vary by module. The installer can print a full grouped list:

```bash
./install.sh --print-deps
```

### Arch Linux: быстрый набор

```bash
# Основной набор (часть пакетов может быть в AUR — используйте yay/paru)
sudo pacman -S niri quickshell-git grim slurp wl-clipboard cliphist \
  networkmanager cava brightnessctl ddcutil lm_sensors power-profiles-daemon \
  pipewire pipewire-pulse wireplumber matugen ttf-jetbrains-mono-nerd \
  jq python curl xdg-utils
# Опционально
yay -S wf-recorder headsetcontrol waypaper
```

Точный список групп и проверку установленного печатает `./install.sh --print-deps`.

### Summary

| Area | Packages/tools | Used by |
|---|---|---|
| Core | `quickshell` (qs), `niri`, Qt6 QML/Wayland modules, bash/coreutils/findutils/grep/sed/gawk/procps/iproute2/curl | Shell, bar, services, utilities |
| Audio & media | `pipewire`, `wireplumber`/`pipewire-pulse`, `wpctl`/Pulse tools, `cava`, MPRIS players | Volume, audio popup/page, media, Cava, headphone battery (best-effort) |
| Network | `networkmanager` (`nmcli`), `ip` | Network module/popup/page |
| Clipboard | `wl-clipboard` (`wl-copy`), `cliphist` | Clipboard menu/history |
| Screenshots & recording | `grim`, `slurp`, `wl-clipboard`; optional `wf-recorder` or `wl-screenrec`, `xdg-utils` | Screenshot/recording IPC, notification previews, bar recording indicator |
| Theming / wallpaper | `matugen`, `waypaper` (optional, for automatic color selection preset) | Color presets, automatic color selection |
| Fonts/icons | JetBrainsMono Nerd Font (+ emoji font recommended) | Icons/glyphs across UI |
| Optional | `upower`, `headsetcontrol`, `playerctl`, `nm-connection-editor`, `polkit` | Best-effort battery fallbacks, media helper, Wi-Fi fallback, greeter/system actions |
| Greeter | `greetd`, `niri`, `quickshell`, `systemd`, `polkit` | `greeter/` deployment and session/login UI |

> Some integrations are best-effort and depend on hardware/drivers/tools (e.g. headphone battery).

## Installation

### Quick (Arch Linux)

Clone the repository to a neutral location, then install/link it into your Quickshell config directory:

```bash
git clone https://github.com/<owner>/<repo>.git ~/src/quickshell-config
cd ~/src/quickshell-config
./install.sh --all
```

> Replace the clone URL with your repository URL/fork. The installer links or copies the source directory to `${XDG_CONFIG_HOME:-~/.config}/quickshell` by default. Do not clone directly into the target config directory if you plan to use `--link`.

`--all` installs dependencies (auto-detects `pacman`, uses `yay`/`paru` for AUR packages when available) and symlinks the repo to `~/.config/quickshell`.

### Installer options

```bash
./install.sh --help
```

Common usage:

```bash
./install.sh --print-deps                 # show dependency groups
./install.sh --deps                       # install dependencies
./install.sh --link                       # symlink repo -> ~/.config/quickshell
./install.sh --copy                       # copy repo -> ~/.config/quickshell
./install.sh --deps --link --yes          # non-interactive where safe
./install.sh --aur-helper paru --deps     # choose AUR helper
./install.sh --greeter                    # install greetd greeter (sudo, system-wide)
```

- Dependency auto-install currently targets **Arch Linux** (`pacman`, optional AUR helper). On other distributions, run `--print-deps` and install equivalents manually.
- `--link`/`--copy` refuse to operate when source and target are the same path, and create a timestamped backup before replacing an existing target.

### Manual setup

1. Install dependencies for the modules you use (see `./install.sh --print-deps`).
2. Clone this repository to a neutral directory (for example `~/src/quickshell-config`).
3. Link or copy it to `${XDG_CONFIG_HOME:-~/.config}/quickshell`:
   ```bash
   ./install.sh --link
   # or
   ./install.sh --copy
   ```
4. Ensure required services are running (examples):
   - `NetworkManager`
   - user session: `pipewire`, `pipewire-pulse`, `wireplumber`
5. (Optional) Start clipboard history watcher: `wl-paste --watch cliphist store`
6. Launch:
   ```bash
   qs -p "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/shell.qml"
   # or, if installed as the default quickshell config directory:
   qs -c quickshell
   ```

## Usage

- Run the shell with `qs -p /path/to/quickshell/shell.qml`.
- Theming presets are managed from the Control Center (Matugen presets, automatic color selection theme, custom palettes). Matugen presets and automatic color selection update `${XDG_CONFIG_HOME:-~/.config}/quickshell/matugen-colors.json` (the cache path is still read as a legacy fallback).
- Bar style, interface style (`glass`, `classic`, or `obsidian`), and color preset state are persisted in XDG config/state files (see Configuration files below).
- Desktop widgets sit on the desktop layer as two independent panels: clocks (top-right by default) and stats (top-left by default). All settings live in Control Center → "Виджеты": `clockStyle` (`digital` or `analog`), corner and seconds for the clock panel; `statsMode` (`rings` or a live 60-second history `graph`), corner and row/column layout for the stats panel. Panels no longer intercept right clicks. Режим редактирования включается в Control Center → "Виджеты" → "Редактировать виджеты" (или `qs ipc call widgetedit toggle`); в нём часы и статистику можно перетаскивать внутри доступной области экрана; edges snap within 12px and the position is saved as normalized screen coordinates. "Сбросить положение" (or `qs ipc call widgetedit reset`) restores corner anchoring. Кольца статистики рисуются через `Shape`/`PathAngleArc` с плавной интерполяцией значения между опросами (~30 кадров/с, чтобы не перерисовывать геометрию дуги на каждом кадре); анимация останавливается, когда панель скрыта. In edit mode, corner handles resize widgets; the same `clockScale`/`statsScale` values are available as "Размер" sliders on the page and are clamped to 0.7–1.8. Settings are stored in `${XDG_CONFIG_HOME:-~/.config}/quickshell/widget-config.json`; older configs are migrated automatically.

## Configuration

### `bar-config.json`

Stored at `${XDG_CONFIG_HOME:-~/.config}/quickshell/bar-config.json` (defaults: `bar-config.default.json`).

| Field | Type | Description |
|---|---|---|
| `configVersion` | number | Config schema version (current: `4`). Older versions are migrated on load; version 4 adds the `updates` module to the right section. |
| `style` | string | Bar style: `islands`, `dynamic`, `monolithic`, or `full`. |
| `moduleOrder` | object | Module ids per section: `left`, `center`, `right`. |
| `hiddenModules` | array | Module ids hidden from the bar. |
| `compact` | bool | Reduced module style for sound (`volume`), load (`sysmon`) and Wi-Fi (`network`): those modules render as a small ring gauge with the module icon inside — the ring is bound to the real value (volume, CPU/RAM, Wi-Fi signal). Other modules are unchanged. |

Known module ids from `BarConfig.qml`: `workspaces`, `window`, `mpris`, `clock`, `volume`, `sysmon`, `updates`, `layout`, `network`, `tray`, `power`.

### Updates

`UpdatesService.qml` (singleton) polls the pending package updates with `checkupdates` when available, otherwise falls back to `pacman -Qu`, and caches the result. The bar shows an `updates` island (icon `󰚰`, count when non-zero); clicking it opens Control Center → "Обновления". That page lists the pending packages and offers "Проверить" (re-run the check) and "Обновить" (opens a terminal running `sudo pacman -Syu`). `checkupdates` is the safer source — install it via `pacman -S pacman-contrib`; without it the shell uses `pacman -Qu`.

### `dock-config.json`

Stored at `${XDG_CONFIG_HOME:-~/.config}/quickshell/dock-config.json` (defaults: `dock-config.default.json`).

| Field | Type | Description |
|---|---|---|
| `configVersion` | number | Config schema version (current: `1`). |
| `enabled` | boolean | Whether the dock feature is enabled. |
| `iconSize` | number | Icon size in pixels, clamped to `24`–`56` (default `36`). |
| `position` | string | Dock edge: `bottom`, `left`, `right`, or `top` (default `bottom`). |
| `pinnedApps` | array | Pinned application ids (`.desktop` names). |

Missing or invalid `position` values fall back to `bottom`; older configs without the field keep working.

### `font-config.json`

Stored at `${XDG_CONFIG_HOME:-~/.config}/quickshell/font-config.json` (default: `font-config.default.json`). The UI typeface is chosen in Control Center → "Шрифты" and applied to the whole shell (bar, popups, menus, Control Center).

| Field | Type | Description |
|---|---|---|
| `configVersion` | number | Config schema version (current: `1`). |
| `family` | string | Active font family. Must be one of the families listed in `FontConfig.qml` (`availableFonts`); invalid values fall back to the default. |
| `scale` | number | Global font scale multiplier applied to every `font.pixelSize` (clamped to `0.8`–`1.5`, default `1.0`). Changed via the size presets/slider on the same page. |

Curated families (all Nerd Font–patched, so bar/UI glyphs keep rendering): `JetBrainsMono Nerd Font` (default), `FiraCode Nerd Font`, `Hack Nerd Font`, `CaskaydiaCove Nerd Font`, `SauceCodePro Nerd Font`, `MesloLGS Nerd Font`. The extra families are not bundled — install them into your user font dir (`pacman -S ttf-firacode-nerd ttf-hack-nerd …` or the Nerd Fonts releases into `~/.local/share/fonts`) so the tiles render in their own typeface; otherwise they fall back to an available font.

### UI style

Interface style and glass tuning are stored in `${XDG_CONFIG_HOME:-~/.config}/quickshell/ui-style.json` (defaults: `ui-style.default.json`).

| Field | Type | Description |
|---|---|---|
| `uiStyleVersion` | number | Config schema version (current: `6`). |
| `uiStyle` | string | Interface style: `glass`, `classic`, or `obsidian`. |
| `glassOpacity`, `glassHighlightStrength`, `glassBorderStrength` | number | Glass appearance tuning (`0.5`–`1`, `0`–`1`, `0`–`1`). |
| `glassBlur`, `sheenEnabled` | boolean | Glass effects toggles. |
| `glassPreset` | string | Glass tuning preset id (`light`, `balanced`, `strong`, or empty for custom). |

Older configs are migrated on load: `obsidian` glass presets map to `uiStyle: "obsidian"`, empty presets with `glassEnabled: false` map to `classic`, and other configs map by `glassEnabled`. Version 6 removes the wallpaper-copy lens and its refraction/aberration fields; obsolete keys (`glassTint`, `glassRefraction`, `glassAberration`, `glassNoise`, `glassBlurStrength`, `glassEdgeWidth`, `glassEnabled`) are ignored without errors. In the `glass` style every surface is a native transparent layer over niri's blur of the real background, with an overlay shader adding SDF bevel highlights and a cursor light (`shaders/liquidglass.frag`, compiled to `shaders/liquidglass.frag.qsb` with `/usr/lib/qt6/bin/qsb --qt6 -o shaders/liquidglass.frag.qsb shaders/liquidglass.frag`). Buttons and tiles in `glass` use translucent fills (`Theme.emphasis`, `accentButton`, `hoverButton`, `chipFill`) with light text (`onAccent`) instead of solid accent blocks. Blur strength, vibrancy and grain are configured in niri (`blur { passes, noise }` and the `background-effect` layer rule for `^quickshell`).

Keep the layer-rule `saturation` neutral (`1.00`). Values above `1.0` also affect full-screen transparent desktop-widget surfaces and tint the whole wallpaper blue. A working niri setup:

```kdl
blur { passes 3 }

layer-rule {
    match namespace="^quickshell"
    background-effect {
        xray false
        saturation 1.00
        noise 0.000
    }
}
```

`xray false` blurs what is actually under the surface; `noise 0.000` removes grain.

### Color presets

Color preset selection is stored in `${XDG_CONFIG_HOME:-~/.config}/quickshell/color-presets.json` (defaults: `color-presets.default.json`):

- `active`: preset id selected in Control Center.
- `wallpaperMode`: `dark` or `light` for automatic color selection Matugen mode.

Built-in presets are defined in `ControlCenter.qml` (Matugen seed presets, custom palettes like Stone Trio, and automatic color selection preset).

### Добавление настроек и страниц Control Center

Порядок для новой настройки:

1. **Хранение.** Если настройка относится к сервису, создайте/расширьте singleton (например `FooConfig.qml`) с дефолтами в `foo-config.default.json` и полями `configVersion`, плюс runtime-файл `${XDG_CONFIG_HOME:-~/.config}/quickshell/foo-config.json` (не коммитится, см. `.gitignore`). Валидируйте значения при загрузке (clamp/сброс битых) и подключите `ConfigGuard.reportBroken(...)` / `reportSanitized(...)`, как в `BarConfig.qml` и `NotificationService.qml`. Зарегистрируйте singleton в `qmldir`.
2. **Сохранение.** Пишите JSON через `FileView`/временный `Process` (атомарно: временный файл + `mv`) и сохраняйте `watchChanges` для внешних правок. Не используйте внешние тени и постоянные таймеры: анимация только по событию, поверхности — через `GlassSurface`, цвета/шрифты/радиусы — из `Theme`, пустые состояния и ошибки — через `StatusMessage`.
3. **Страница ЦУ.** Добавьте `controlcenter/CCFooPage.qml` на `Item` с `property var cc: null`; внутри используйте `CCTile`/`CCTileGrid`, `GlassSurface`, `Theme` и существующие элементы. Добавьте запись `{ id: "foo", icon: "…", label: "…" }` в `ControlCenter.qml` → `pages`, `Loader` с `source: "controlcenter/CCFooPage.qml"` в `pageArea` и ветку в `contentCount`/переходах клавиатуры, если страница нестандартная. Доступ из IPC: `qs ipc call controlcenter open foo`. Если у страницы есть поименованные настройки, добавьте их в `ControlCenter.qml` → `searchIndex` (`{ page: "foo", label: "…", kw: "…" }`), чтобы они находились через поиск ЦУ.
4. **Тексты.** Пользовательские строки — на русском; даты/время и склонения — через `I18n`.
5. **Проверка.** `timeout 8 qs -p shell.qml` (без QML-предупреждений), затем живой IPC-вызов и `git status`.

### Adding a module

1. Create a module component (usually `*Module.qml`) and expose a compact bar API (`implicitWidth/implicitHeight`, popup hooks/properties as needed).
2. Register it in `shell.qml` as a bar island/item with a `moduleId` and layout anchoring compatible with `BarConfig.visibleOrder(...)`.
3. Add module metadata/id to `BarConfig.qml` (`defaultModuleOrder`, `moduleMeta`, and any layout expectations).
4. If it needs Control Center controls, add a page/section in `ControlCenter.qml` and wire service/singleton state.
5. External commands проверяйте через `Dependencies` (`Dependencies.available("id")` / `Dependencies.has("cmd")`), а не отдельными `command -v` в каждом сервисе.
6. Run `qmllint` for touched QML files and verify in a running `qs` session.

## IPC

Quickshell IPC targets are registered with `IpcHandler`. Inspect available targets and signatures at runtime:

```bash
qs ipc show
```

For the default configuration (`~/.config/quickshell/shell.qml`) call functions directly with `qs ipc call`. If the shell was started from another path/config, pass the same `-p` before `ipc`:

```bash
qs ipc call <target> <function> [args...]
qs -p /path/to/quickshell ipc call <target> <function> [args...]
```

| Target | Functions | Examples |
|---|---|---|
| `controlcenter` | `toggle()`, `open(page)`, `search(query)` where page is a Control Center page id (`network`, `audio`, `display`, `notifications`, `bar`, `dock`, `widgets`, `fonts`, `updates`, `colors`, `power`, `general`) | `qs ipc call controlcenter toggle`<br>`qs ipc call controlcenter open notifications`<br>`qs ipc call controlcenter search шрифт` |
| `launcher` | `toggle()` | `qs ipc call launcher toggle` |
| `notifications` | `open()` (opens Control Center on the Notifications page), `clear()`, `count()` | `qs ipc call notifications open`<br>`qs ipc call notifications clear` |
| `dnd` | `toggle()`, `enable()`, `disable()`, `set(on\|off\|toggle)`, `status()` | `qs ipc call dnd toggle`<br>`qs ipc call dnd status` |
| `style` | `set(glass\|classic\|obsidian)`, `cycle()`, `current()` | `qs ipc call style set classic`<br>`qs ipc call style cycle` |
| `screenshot` | `captureArea()`, `captureScreen()`, `captureWindow()`, `recordStart()`, `recordStop()`, `recordToggle()`, `status()`, `setDirectory(path)`, `setRecordingDirectory(path)` | `qs ipc call screenshot captureArea`<br>`qs ipc call screenshot recordToggle`<br>`qs ipc call screenshot status` |
| `lock` | `lock()` | `qs ipc call lock lock` |
| `clipboard` | `toggle()` | `qs ipc call clipboard toggle` |
| `powermenu` | `toggle()` | `qs ipc call powermenu toggle` |
| `networkpopup` | `toggle()` | `qs ipc call networkpopup toggle` |
| `audiopopup` | `toggle()` | `qs ipc call audiopopup toggle` |
| `playerpopup` | `toggle()` | `qs ipc call playerpopup toggle` |
| `calendar` | `toggle()` | `qs ipc call calendar toggle` |
| `weather` | `toggle()` | `qs ipc call weather toggle` |
| `thememenu` | `toggle()` | `qs ipc call thememenu toggle` |
| `widgetedit` | `toggle()`, `setEnabled(bool)`, `reset()` | `qs ipc call widgetedit toggle` |

Functions that return a value (for example `style current`, `dnd status`, `notifications count`) print the result to stdout.

### Niri keybinds (example)

Replace `qs` with an absolute path if needed. If the shell is not the default Quickshell configuration, pass `-p /path/to/quickshell` before `ipc` in every binding.

```kdl
binds {
    Mod+A { spawn "qs" "ipc" "call" "controlcenter" "toggle"; }
    Mod+Shift+A { spawn "qs" "ipc" "call" "controlcenter" "open" "general"; }
    Mod+Space { spawn "qs" "ipc" "call" "launcher" "toggle"; }
    Mod+V { spawn "qs" "ipc" "call" "clipboard" "toggle"; }
    Mod+Shift+N { spawn "qs" "ipc" "call" "notifications" "open"; }
    Mod+Shift+D { spawn "qs" "ipc" "call" "dnd" "toggle"; }
    Mod+Shift+S { spawn "qs" "ipc" "call" "style" "cycle"; }
    Mod+Alt+L { spawn "qs" "ipc" "call" "lock" "lock"; }
    Mod+Shift+L { spawn "qs" "ipc" "call" "lock" "lock"; }
    Mod+Alt+C { spawn "qs" "ipc" "call" "calendar" "toggle"; }
    Print { spawn "qs" "ipc" "call" "screenshot" "captureArea"; }
    Mod+Print { spawn "qs" "ipc" "call" "screenshot" "captureScreen"; }
    Mod+Shift+Print { spawn "qs" "ipc" "call" "screenshot" "captureWindow"; }
    Mod+Alt+R { spawn "qs" "ipc" "call" "screenshot" "recordToggle"; }
}
```

### Screenshots and screen recording

`ScreenshotService.qml` captures with `niri msg action screenshot-*` when available and falls back to `grim`/`slurp`. Files are written to the configured directory (absolute or `~/...`), copied to the clipboard, and announced with a notification that includes a preview and an "Открыть" action. Folder fields live in Control Center → General.

- Config: `${XDG_CONFIG_HOME:-~/.config}/quickshell/screenshot-config.json` (defaults in `screenshot-config.default.json`), fields: `directory`, `recordingDirectory`, `showNotification`; invalid paths reset to defaults.
- Window/area/screen screenshots use an explicit absolute `--path`, so niri's own `screenshot-path` setting is not required.
- Screen recording uses `wf-recorder` if installed, otherwise `wl-screenrec`; when neither is present the shell reports a clear error. While recording, a red `REC` indicator appears in the bar — click it to stop. Stopping sends `SIGINT` so the file is finalized, with a hard-kill fallback.

`lock` starts `LockScreen.qml` in a separate Quickshell process; it uses `WlSessionLock` and PAM (`/etc/pam.d/quickshell`, with `auth required pam_unix.so` and `account required pam_unix.so`). Configure a PAM service for your user if the file is not present. Keep an emergency TTY or a kill command available when testing lock screens.

## Weather

Weather implementation is code-backed in `WeatherModule.qml` / `WeatherPopup.qml`:

- **Provider/request**: `curl -s --max-time 10 "https://wttr.in/<city-or-empty>?M&format=%C|%t|%f|%h|%w|%l&lang=<lang>"` (`M` forces metric units; `lang` defaults to `ru`)
- **API key**: none used by current code.
- **Config**: `${XDG_CONFIG_HOME:-~/.config}/quickshell/weather.json` (defaults: `weather.default.json`), fields: `city` (string, default `""`), `lang` (string, default `"ru"`).
- **City**: optional; when empty, wttr.in determines location by IP.
- **Refresh**: every 15 minutes (`Timer interval: 15 * 60 * 1000`) and on popup open when stale/missing.
- **Data sent externally**: HTTPS request to `wttr.in`; when `city` is set, it is included in the URL path. No additional API key is sent by this code. Exact geolocation/IP behavior is determined by wttr.in and is not asserted here.

## Greeter (optional, greetd)

The greeter lives in `greeter/` and is intended for a `greetd` + Niri + Quickshell setup.

### What gets installed system-wide

`./install.sh --greeter` (or `cd greeter && ./deploy.sh --install`) installs:

| Path | Purpose |
|---|---|
| `/etc/xdg/quickshell/greeter/launch.sh` | Greeter launcher run by greetd |
| `/etc/xdg/quickshell/greeter/shell.qml` | Greeter UI |
| `/etc/polkit-1/rules.d/50-greeter.rules` | Polkit rule for greeter power actions |

`deploy.sh` also restarts polkit (best effort) and prints manual `greetd` enable/rollback instructions. It does **not** automatically enable/disable display managers.

### Polkit rule (from code)

`greeter/50-greeter.rules` allows user `greeter` to perform these login1 actions without password authentication:

- `org.freedesktop.login1.reboot`
- `org.freedesktop.login1.reboot-multiple-sessions`
- `org.freedesktop.login1.power-off`
- `org.freedesktop.login1.power-off-multiple-sessions`

This includes `*-multiple-sessions` actions, so greeter can reboot/power off even when other sessions are active. Review the rule before installing on multi-user or security-sensitive systems.

### Uninstall

```bash
cd greeter
./deploy.sh --uninstall
```

This removes only the known greeter files/rule managed by `deploy.sh`. If you enabled `greetd`, disable it and re-enable your display manager manually.

## Configuration files

Defaults are shipped in the repository as `*.default.json`. On first run, the shell falls back to defaults and creates runtime files in XDG directories.

При старте `ConfigGuard` проверяет конфиги: битый JSON сохраняется рядом как `<имя>.bak` (например `bar-config.json.bak`), значения сбрасываются на безопасные дефолты, а пользователь получает одно уведомление «Настройки проверены». Отсутствующие внешние команды проверяет singleton `Dependencies` — он один раз за сессию показывает уведомление со списком того, что стоит установить, а сервисы не запускают бесполезные процессы.

| File | Purpose | Default in repo | Runtime location |
|---|---|---|---|
| `bar-config.json` | Bar style and module order/visibility | `bar-config.default.json` | `${XDG_CONFIG_HOME:-~/.config}/quickshell/bar-config.json` |
| `font-config.json` | UI font family | `font-config.default.json` | `${XDG_CONFIG_HOME:-~/.config}/quickshell/font-config.json` |
| `color-presets.json` | Active color preset and wallpaper color mode | `color-presets.default.json` | `${XDG_CONFIG_HOME:-~/.config}/quickshell/color-presets.json` |
| `ui-style.json` | Glass/style UI settings | `ui-style.default.json` | `${XDG_CONFIG_HOME:-~/.config}/quickshell/ui-style.json` |
| `usage.json` | Launcher frecency/usage history | `usage.default.json` | `${XDG_STATE_HOME:-~/.local/state}/quickshell/usage.json` |
| `matugen-colors.json` | Generated Matugen palette | `matugen-colors.default.json` | `${XDG_CONFIG_HOME:-~/.config}/quickshell/matugen-colors.json` |
| `weather.json` | Weather city/language | `weather.default.json` | `${XDG_CONFIG_HOME:-~/.config}/quickshell/weather.json` |
| `screenshot-config.json` | Screenshot/recording folders and notification toggle | `screenshot-config.default.json` | `${XDG_CONFIG_HOME:-~/.config}/quickshell/screenshot-config.json` |

To reset a specific area, remove the corresponding runtime file and restart/reload Quickshell; defaults will be used again.

## Troubleshooting

- **Missing icons/glyphs/squares**: install a Nerd Font (JetBrainsMono Nerd Font recommended) and an emoji font; restart Quickshell after font changes.
- **No audio controls/devices**: verify PipeWire/WirePlumber user services are running. Current code uses `wpctl set-mute @DEFAULT_SOURCE@ toggle` for microphone mute toggles and `pactl get-default-sink`/`pactl info`/`pactl list sinks` for sink enumeration/default detection in audio UI (see `VolumeModule.qml`, `ControlCenter.qml`, `AudioPopup.qml`).
- **No network info**: verify `NetworkManager` is running and `nmcli` is available.
- **Clipboard history empty**: start a watcher such as `wl-paste --watch cliphist store`.
- **Screenshots fail**: install `grim` and `slurp`; window/screen capture uses `niri msg action screenshot-*` when available. **Recording fails**: install `wf-recorder` or `wl-screenrec`.
- **Wallpaper theme not applied**: check `waypaper` config (`~/.config/waypaper/config.ini`) and `matugen` availability.

## Uninstall

```bash
# Remove symlinked/copied config target
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"

# Optional: remove runtime state/cache
rm -rf "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell"
rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"

# If greeter was installed:
cd /path/to/repo/greeter && ./deploy.sh --uninstall
```

If you used `--copy`, remove the copied target; if you used `--link`, removing the symlink does not delete the source repo.

## Verified versions

- Quickshell: `0.3.2` (revision `9b0f339b19057f4731bf3b48293307d7ef241671`, AUR `quickshell-git`).
- Niri: `26.04` (`8ed0da4`).
- Wayland-композитор: Niri; проверено на экране 1920×1080, масштаб 1.

## Credits

- [Quickshell](https://quickshell.outfoxxed.me/) for the shell framework.
- [Niri](https://github.com/YaLTeR/niri) for compositor integration/workflow assumptions.
- [Matugen](https://github.com/InioX/matugen) for palette generation.
- Catppuccin/Mocha-inspired defaults and other preset names referenced in code/UI.

## Screenshots

Три стиля интерфейса (один и тот же бар в стилях `glass`, `classic`, `obsidian`; переключение — `qs ipc call style set <имя>` или Control Center → «Тема»):

| Стекло (`glass`) | Классика (`classic`) | Обсидиан (`obsidian`) |
|---|---|---|
| ![Бар в стиле glass](docs/screenshots/style-glass.png) | ![Бар в стиле classic](docs/screenshots/style-classic.png) | ![Бар в стиле obsidian](docs/screenshots/style-obsidian.png) |

Скриншоты сняты через `grim -g "0,0 1920x64"`; файлы лежат в `docs/screenshots/`.

## Notes

- **Icons:** the UI relies heavily on Nerd Font glyphs (JetBrainsMono Nerd Font). Install a Nerd Font for correct icon rendering.
- **Hardware/tool-dependent features:** headphone battery and some device details are best-effort and may be unavailable depending on devices/backends.
- **State files:** runtime files live in XDG config/state/cache directories; repository `*.default.json` files are templates/defaults.
- **Compositor:** this config is tailored for a Niri/Wayland environment (workspace/layout integration, IPC/keybind workflow).

## License

This repository is licensed under the [MIT License](./LICENSE).
