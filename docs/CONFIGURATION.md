# Configuration reference

← [Back to README](../README.md)

## Configuration files

Defaults are shipped in the repository as `*.default.json`. On first run, the shell falls back to defaults and creates runtime files in XDG directories.

При старте `ConfigGuard` проверяет конфиги: битый JSON сохраняется рядом как `<имя>.bak` (например `bar-config.json.bak`), значения сбрасываются на безопасные дефолты, а пользователь получает одно уведомление «Настройки проверены». Отсутствующие внешние команды проверяет singleton `Dependencies` — он один раз за сессию показывает уведомление со списком того, что стоит установить, а сервисы не запускают бесполезные процессы.

| File | Purpose | Default in repo | Runtime location |
|---|---|---|---|
| `bar-config.json` | Bar edge, style and module order/visibility | `bar-config.default.json` | `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/bar-config.json` |
| `monitor-layouts.json` | [Independent layouts and shortcut target](MONITOR-PLACEMENT.md) | `monitor-layouts.default.json` | `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/monitor-layouts.json` |
| `font-config.json` | UI font family | `font-config.default.json` | `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/font-config.json` |
| `color-presets.json` | Active color preset and wallpaper color mode | `color-presets.default.json` | `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/color-presets.json` |
| `ui-style.json` | Glass/style UI settings | `ui-style.default.json` | `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ui-style.json` |
| `usage.json` | Launcher frecency/usage history | `usage.default.json` | `${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/usage.json` |
| `matugen-colors.json` | Generated Matugen palette | `matugen-colors.default.json` | `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/matugen-colors.json` |
| `weather.json` | Weather city/language | `weather.default.json` | `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/weather.json` |
| `screenshot-config.json` | Screenshot/recording folders and notification toggle | `screenshot-config.default.json` | `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/screenshot-config.json` |

To reset a specific area, remove the corresponding runtime file and restart/reload Quickshell; defaults will be used again.

<a id="control-center"></a>

## Settings

**Тема** groups Цвета and Шрифты. **Система** groups Питание and Обновления.
Click the chevron or group name to expand or collapse its sidebar submenu.
Select a child entry or press Ctrl+Tab to switch within a group. Search and IPC
expand the matching group and open the page directly. The page IDs remain `colors`, `fonts`, `power` and `updates`.

The RU / EN switch in the Settings header changes the shell language immediately.
The selection defaults to Russian and is stored separately in
`${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/language.json`. Clicking the keyboard
indicator on the bar uses the active compositor’s input layout, independently of this setting.

Use **Тема → Цвета → Экспорт темы** to save a `fenestra-theme-*.json` file.
**Импорт темы** reads only the style, palette, preset settings and font, even
from a full backup. It leaves the wallpaper, bar layout and other settings alone.

## `monitor-layouts.json`

Layout Studio stores per-display overrides for the bar, dock, detached island, clock, statistics, extension shelf and grid. The optional target controls where notifications and keyboard commands appear. The shell reads the shared files below for defaults. It preserves an invalid or unsupported layout file until you repair it. See [Multi-monitor layouts](MONITOR-PLACEMENT.md) for identity, migration and reconnect behavior.

## `bar-config.json`

Stored at `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/bar-config.json` (defaults: `bar-config.default.json`).

| Field | Type | Description |
|---|---|---|
| `configVersion` | number | Config schema version (current: `6`). Older versions migrate automatically. |
| `style` | string | Bar style: `islands`, `dynamic`, `monolithic`, or `full`. |
| `position` | string | `top`, `bottom`, `left`, or `right`; top by default. Side bars use a compact, scrollable vertical layout. |
| `workspaceStyle` | string | Workspace indicators: `pills`, `beads` or `tabs`. |
| `enabled` | bool | Global status-bar visibility, true by default. Per-output profiles may override it. |
| `preferredOutput` | string | Exact display connector; `""` uses Auto. The dock has its own independent selection. |
| `outputProfiles` | object | Local edge and visibility overrides (dock also accepts icon size). See [monitor placement](MONITOR-PLACEMENT.md). |
| `moduleOrder` | object | Module ids per section: `left`, `center`, `right`. On a side bar these become top, center and bottom; order is preserved. |
| `hiddenModules` | array | Module ids hidden from the bar. |
| `compact` | bool | Reduced module style for sound (`volume`), load (`sysmon`) and Wi-Fi (`network`): those modules render as a small ring gauge with the module icon inside — the ring is bound to the real value (volume, CPU/RAM, Wi-Fi signal). Other modules are unchanged. |

Known module ids from `BarConfig.qml`: `workspaces`, `window`, `mpris`, `clock`, `volume`, `sysmon`, `updates`, `layout`, `network`, `tray`, `power`.

Choose the bar edge in **Settings → Bar → Bar edge**. With **Dynamic Island**, the notch meets the selected screen edge; only its silhouette turns, so labels, media controls, and workspaces stay upright. The notch stays in place while overflowing modules scroll. The Layout Studio diagram follows the selected edge. Bottom/side popups open toward the usable display area. The Dock reveal strip moves inside the bar if they share an edge.

## Updates

Settings → System → Power contains two independent update pages.

### Pacman

The Pacman page checks system packages with `checkupdates` when available, otherwise shows the cached local package database via `pacman -Qu`. The bar and Dynamic Island update count refers exclusively to Pacman packages. A check may synchronize a separate temporary database, never the main package database; the cached fallback is explicitly marked and may be stale. The check never installs packages; the update action opens a terminal for the user to confirm a full system upgrade (`sudo pacman -Syu`). Never synchronize and install individual packages using a partial upgrade. For a fresh check, install pacman-contrib as part of a full system upgrade.

### Fenestra

The Fenestra updates page independently compares the installed shell revision with the public repository's master branch and lists commits. **Check Fenestra** remains read-only. **Update Fenestra** is a separate, explicitly confirmed action available for a known, unmodified copied installation in the default XDG configuration directory. Linked checkouts and custom config paths must be updated manually. The updater does not update Pacman, modify the compositor or change the wallpaper.

The updater fetches the exact confirmed master commit using Git (no credentials or sudo). If master moves, the local code was edited, or recording/locking is active, it refuses the update. After validating the snapshot it stops only that Quickshell instance, copies runtime preferences and profiles, and atomically exchanges directories. It restarts and checks the new shell's IPC; if launch fails, it attempts to restore and restart the previous copy. **Roll back version** restores the latest retained recovery copy and settings; settings changed since the update remain in the exchanged backup. A restart check does not guarantee that all future UI behavior is correct. The recovery directory name is displayed in the updates page. See [update and rollback](FENESTRA-2.md#update-and-rollback) for terminal recovery if the shell cannot open.

For a copied installation, prefer the built-in update above. If you cannot open the shell, update your separate master checkout without discarding local work, stop the installed Quickshell instance and run `./install.sh --update` from that checkout. Keep the printed recovery directory. For a linked installation, update the linked checkout and restart Quickshell instead.


The first built-in update from the tagged v0.4.1 also recovers settings snapshots
left in the old installation's `.before-import-*` directories. Once the old worker
releases its lock, the new shell copies recognized regular settings files into
missing snapshot directories. It leaves the active preferences and rollback copy
in place. Existing snapshot directories and symlinks are skipped.

## `dock-config.json`

Stored at `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/dock-config.json` (defaults: `dock-config.default.json`).

| Field | Type | Description |
|---|---|---|
| `configVersion` | number | Config schema version (current: `1`). |
| `enabled` | boolean | Whether the dock feature is enabled. |
| `iconSize` | number | Icon size in pixels, clamped to `24`–`56` (default `36`). |
| `magnification` | boolean | Enlarge icons on hover when motion is enabled (default `true`). |
| `zoomPercent` | number | Maximum extra icon size in percent before motion profile scaling, `10`–`100` (default `70`). |
| `zoomRadius` | number | Distance in dock cells at which enlargement falls to zero, `2`–`5` (default `3`). |
| `zoomSpeed` | number | Transition speed in percent, `50`–`200` (default `100`). |
| `position` | string | Dock edge: `bottom`, `left`, `right`, or `top` (default `bottom`). |
| `pinnedApps` | array | Pinned application ids (`.desktop` names). |

Missing or invalid `position` values fall back to `bottom`; older configs without the field keep working. If the pinned icons do not fit, scroll over the dock to reach them. The dock respects the bar’s reserved edge and keeps the configured icon size; drag a visible icon to reorder it.

Tune these options under **Settings → Desktop → Dock**. Click a running pin to
cycle through its windows or middle-click it for a new instance. Right-click
to choose a window, launch again or unpin. Hovering a window row can show a
single frame if the compositor exposes a unique matching window. The list
remains usable without screen capture.

## `font-config.json`

Stored at `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/font-config.json` (default: `font-config.default.json`). The UI typeface is chosen in Settings → "Тема" → "Шрифты" and applied to the whole shell (bar, popups, menus, and the Settings panel).

| Field | Type | Description |
|---|---|---|
| `configVersion` | number | Config schema version (current: `1`). |
| `family` | string | Active font family. Must be one of the families listed in `FontConfig.qml` (`availableFonts`); invalid values fall back to the default. |
| `scale` | number | Global font scale multiplier applied to every `font.pixelSize` (clamped to `0.8`–`1.5`, default `1.0`). Changed via the size presets/slider on the same page. |

Curated families (all Nerd Font–patched, so bar/UI glyphs keep rendering): `JetBrainsMono Nerd Font` (default), `FiraCode Nerd Font`, `Hack Nerd Font`, `CaskaydiaCove Nerd Font`, `SauceCodePro Nerd Font`, `MesloLGS Nerd Font`. The extra families are not bundled — install them into your user font dir (`pacman -S ttf-firacode-nerd ttf-hack-nerd …` or the Nerd Fonts releases into `~/.local/share/fonts`) so the tiles render in their own typeface; otherwise they fall back to an available font.

## UI style

Interface style and glass tuning are stored in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ui-style.json` (defaults: `ui-style.default.json`).

| Field | Type | Description |
|---|---|---|
| `uiStyleVersion` | number | Config schema version (current: `7`). |
| `uiStyle` | string | Interface style: `glass`, `classic`, or `material`. |
| `glassOpacity`, `glassHighlightStrength`, `glassBorderStrength` | number | Glass appearance tuning (`0.5`–`1`, `0`–`1`, `0`–`1`). |
| `glassAdaptive` | boolean | Adjust glass density using palette contrast and blur state without sampling the desktop. Defaults to `true`. |
| `glassBlur` | boolean | Request compositor blur for Glass. |
| `sheenEnabled` | boolean | Master animation switch in all styles (default `true`). |
| `motionProfile` | string | Motion profile: `calm`, `standard` (default), `expressive`, or `reduced` (no motion). |
| `motionSpeed` | number | Playback speed multiplier, `0.5`–`2.0` (default `1.0`; `2` halves animation durations). |
| `glassPreset` | string | Glass tuning preset id (`light`, `balanced`, `strong`, or empty for custom). |

Older configs are migrated on load: `obsidian` glass presets map to `uiStyle: "material"`, empty presets with `glassEnabled: false` map to `classic`, and other configs map by `glassEnabled`. Version 6 ignores obsolete keys (`glassTint`, `glassRefraction`, `glassAberration`, `glassNoise`, `glassBlurStrength`, `glassEdgeWidth`, `glassEnabled`). Version 7 preserves the old master switch and adds motion preferences with the previous standard 1× timings as defaults.

Open **Settings → Theme → Animations** to change the master switch, playback speed, and expressiveness. Calm reduces spatial travel and overshoot; Expressive increases them, while opacity and color remain monotonic. The Reduced profile, disabled master switch, and active reduced-motion scenarios all disable motion. Stored preferences aren't overwritten by scenarios or when the master switch is off. Resetting animation preferences restores standard motion and 1× playback without overriding an active scenario.

### My themes (formerly Theme Studio)

Open **Settings → Theme → My themes**, run `qs ipc call controlcenter open studio`, or type `: theme studio` in the launcher. The page shows your saved appearance themes with their style, palette, font and scale. Select a theme to preview it in the shell before applying. Use **Save / import** to save the current or previewed look under a new name, or preview a portable JSON theme. Existing `.fenestra-look.json` files remain compatible.

For a new combination, expand **Compose a theme**. The editor includes fixed palettes for Stone Trio, Kanagawa, Nord, Rosé Pine, Catppuccin Latte, and Solarized Light; these can differ from Matugen-generated variants in Colors. Wallpaper-derived colors are kept on the current system when a recipe has no fixed palette. Appearance themes do not include layout, session or application configuration; use Profiles & sessions for those.

**Apply** keeps the selected appearance. **Cancel**, **Esc**, switching to another Settings page, and closing the panel discard the unapplied preview. The **Colors** page still handles Matugen and wallpaper-derived colors, other presets, and import/export. Missing fonts use the normal Qt fallback. Animation settings remain outside the preview.

### Liquid Glass

Run `qs ipc call style set glass` in a running Fenestra session, or select Glass in Settings → Theme. Classic and Material UI keep their solid surfaces. Run `qs ipc call style set material` for rounded controls and tonal surfaces that follow the current palette. Older Obsidian settings migrate to Material UI automatically.

Fenestra draws the panel material in `GlassSurface.qml` with `native.frag.qsb`. The brightest reflections fall on opposite corners. The panel tint responds to text lightness and the opacity setting, and a soft shadow extends beyond the panel without changing the input or blur region. Background blur, if enabled and supported, comes from the compositor. The shell does not install a background layer, capture the desktop or replace player controls. Old `glassSilk` settings are ignored.

The standalone lens has its own image to refract. The native panel shader has no image samplers and cannot bend pixels from other Wayland clients. To evaluate the actual panel material, open the launcher and Settings in Glass mode.

Run `qs -p shell/liquid-glass/preview.qml` to test the lens in a separate window. Drag the controls, click the heart to join or separate the shapes, press Space to animate the background or use the arrow keys to change palettes. The wheel adjusts refraction, Shift + wheel adjusts frost, H hides the icons, R resets the scene and Esc exits.

To exercise the launcher and Settings, run `FENESTRA_TEST_GLASS=1 python3 -m unittest discover -s tests -p test_glass.py -v` in a Wayland session with Quickshell and layer-shell support. This briefly opens both windows in a temporary configuration and checks the native shader’s highlights, shadow and transparency on a test pattern. The standard test suite checks the shader packs and bindings without opening a window.

The compiled Qt 6 shaders are checked in. After changing GLSL, rebuild them from the repository root with Qt Shader Tools:

```sh
for shader in shell/liquid-glass/shaders/*.frag; do
    "${QSB:-/usr/lib/qt6/bin/qsb}" --qt6 -o "$shader.qsb" "$shader" || exit 1
done
"${QSB:-/usr/lib/qt6/bin/qsb}" --qt6 -D NATIVE_GLASS \
    -o shell/liquid-glass/shaders/native.frag.qsb shell/liquid-glass/shaders/liquidglass.frag
```

Buttons and tiles in `glass` use translucent fills (`Theme.emphasis`, `accentButton`, `hoverButton`, `chipFill`) with light text (`onAccent`) instead of solid accent blocks. Blur is a compositor setting, not desktop capture. On Niri, configure strength, vibrancy and grain (`blur { passes, noise }` and the `background-effect` layer rule for `^quickshell`).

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

<a id="optional-control-center-refraction"></a>

### Optional native refraction

The Glass style works without this integration. Refraction of windows behind actual floating panels uses the pinned patched Niri build; it is not a Hyprland option. The compositor samples application windows and lower layers in the composed framebuffer (`xray false`), while the shell paints the material and maintains readable foreground ink. Other foreground Overlay layers are not sampled; the backing follows spatial animation, but cannot independently fade its framebuffer effect on this protocol. The separate layer has the exact lens geometry and no input or keyboard region; it never refracts a full-screen positioning canvas. The precise blur region union for bars, dock and desktop widgets remains ordinary blur because the region protocol does not express each distinct rounded lens.

For opt-in v2 support (including upgrade, version detection and rollback), see [Niri session setup](../integrations/niri/README.md). The running server's version marker is checked, not the installed client version or environment flag alone. Classic and Material remain unchanged; ordinary Niri, Hyprland and old installations retain the normal material/blur fallback. Skip the following legacy manual rule when using the Fenestra-patched build.

To try only the legacy Settings lens with the upstream overlay directly, use a separate [Niri-glass](https://github.com/zaroutt/Niri-glass) session. Tested with overlay `72ee163` on Niri 26.04 (`49fc611`). Keep the following settings out of your normal session.

1. Copy the [layer rule](examples/control-center-niri-glass.kdl) into the test compositor's config. Only the dedicated backing layer matches. Remove any older experimental liquid-glass rule targeting the full-screen `quickshell-controlcenter` surface.
2. Launch the test shell from the checkout with `FENESTRA_NIRI_GLASS=1 qs -p shell/shell.qml`.
3. Select Glass, enable blur and use a dark palette with light text. The example dims bright backgrounds. The reference setup uses two blur passes, offset 1.5 and noise 0.0. These are global compositor options and the example leaves them unchanged.

The optional surface tracks the panel size and position. It accepts no input. The original overlay handles keyboard focus, dragging, dialogs and clicks outside the panel. Light palettes with dark text, disabled blur and non-glass styles skip the extra surface. Restart the shell without the environment variable to revert. The variable is an explicit opt-in, so only set it when the patched compositor and layer rule are both available.

## Color presets

Color preset selection is stored in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/color-presets.json` (defaults: `color-presets.default.json`):

- `active`: stable color-scheme family selected in Settings.
- `colorMode`: `dark` or `light` for every color scheme; `wallpaperMode` is a compatibility mirror.

Automatic colors first query the actual displayed wallpaper from the awww/swww daemon for the Settings output (JSON when available). If neither daemon reports a live image, the Waypaper configuration under XDG_CONFIG_HOME (or ~/.config) is the fallback. Matugen Fidelity normally ranks colors from the image with Lanczos3 resampling. With Pillow or FFmpeg available, Fenestra uses a small sample of the actual image instead of hard-coded gray for Matugen's fallback. If at least 95% of the sample is close to one muted color, it uses that color as the Fidelity seed: a tiny bright object won't tint a whole snow scene. Without either decoder, Matugen still works normally. Generated Material 3 roles map directly into the Fenestra palette, including light/dark inks for player controls. Palette generation itself does not run Matugen templates, set a wallpaper, or run Matugen application hooks; if the selection is missing or generation fails, the previous palette remains. Matugen 4.x and Python 3 are recommended. The single Light/Dark switch regenerates the currently selected family, including Automatic colors. The optional [wallpaper picker](WALLPAPERS.md) is a separate explicit wallpaper action; it previews Matugen colors without changing the saved palette. Select any other family to apply it in that same mode. Old mode-specific IDs are migrated automatically. Stone Trio and Kanagawa keep their original dark custom palettes and use their seeds through Matugen for light mode.

Built-in presets are defined in `ControlCenter.qml` (Matugen seed presets, custom palettes like Stone Trio, and automatic color selection preset).

## Desktop widgets

Desktop widgets sit on the desktop layer as two independent panels: clocks (top-right by default) and stats (top-left by default). All settings live in Settings → "Виджеты": `clockStyle` (`digital` or `analog`), corner and seconds for the clock panel; `statsMode` (`rings` or a live 60-second history `graph`), corner and row/column layout for the stats panel. Panels no longer intercept right clicks. Режим редактирования включается в Settings → "Виджеты" → "Редактировать виджеты" (или `qs ipc call widgetedit toggle`); в нём часы и статистику можно перетаскивать внутри доступной области экрана; edges snap within 12px and the position is saved as normalized screen coordinates. "Сбросить положение" (or `qs ipc call widgetedit reset`) restores corner anchoring. Кольца статистики рисуются через `Shape`/`PathAngleArc` с плавной интерполяцией значения между опросами (~30 кадров/с, чтобы не перерисовывать геометрию дуги на каждом кадре); анимация останавливается, когда панель скрыта. In edit mode, corner handles resize widgets; the same `clockScale`/`statsScale` values are available as "Размер" sliders on the page and are clamped to 0.7–1.8. Settings are stored in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/widget-config.json`; older configs are migrated automatically.

## Weather

Weather implementation is code-backed in `WeatherModule.qml` / `WeatherPopup.qml`:

- **Provider/request**: `curl -s --max-time 10 "https://wttr.in/<city-or-empty>?M&format=%C|%t|%f|%h|%w|%l&lang=<lang>"` (`M` forces metric units; `lang` defaults to `ru`)
- **API key**: none used by current code.
- **Config**: `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/weather.json` (defaults: `weather.default.json`), fields: `city` (string, default `""`), `lang` (string, default `"ru"`).
- **City**: optional; when empty, wttr.in determines location by IP.
- **Refresh**: every 15 minutes (`Timer interval: 15 * 60 * 1000`) and on popup open when stale/missing.
- **Data sent externally**: HTTPS request to `wttr.in`; when `city` is set, it is included in the URL path. No additional API key is sent by this code. Exact geolocation/IP behavior is determined by wttr.in and is not asserted here.

## Screenshots and screen recording

Niri handles focused-screen and focused-window screenshots natively. Hyprland uses `grim -o` for the focused output and, when supported, `grim -T` for the focused window. A window request never silently captures the whole desktop. Region selection uses `slurp` + `grim`. See [Capture and audio](CAPTURE-AUDIO.md) for recording and other Wayland sessions. Files are written to the configured directory (absolute or `~/...`), copied to the clipboard, and announced with a notification that includes a preview and an "Открыть" action. Folder fields live in Settings → General.

- Config: `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/screenshot-config.json` (defaults in `screenshot-config.default.json`), fields: `directory`, `recordingDirectory`, `showNotification`; invalid paths reset to defaults.
- Screenshots have an explicit destination. Fenestra does not rely on Niri's `screenshot-path` or a Hyprland key binding.
- Screen recording uses `wf-recorder` if installed, otherwise `wl-screenrec`; when neither is present the shell reports a clear error. While recording, a red `REC` indicator appears in the bar — click it to stop. Stopping sends `SIGINT` so the file is finalized, with a hard-kill fallback.

## Session lock and PAM

Once the compositor confirms the lock, type on the active screen and press
Enter to submit. Escape clears the field. Use the keyboard indicator or
Ctrl+Space to switch available layouts on Niri and Hyprland. The password
stays on the focused surface. The lock observes login1 via `gdbus monitor`
when available. Sleep discards partial input and invalidates any pending
response. After waking, type a fresh password. This handles an already locked
session. Configure the compositor's lock-before-suspend action separately.

The supported lock action (`qs ipc call lock lock` or Power → Lock screen) first checks the `quickshell` PAM service for a missing, unreadable or plainly malformed file. It reports **Screen is NOT locked** on a failed preflight rather than knowingly trapping you in an unusable password screen. A plausible file permits the normal compositor session lock (`WlSessionLock`), which can only unlock on successful PAM authentication. There is no password bypass or automatic fallback to another service. The check is not a full PAM parser or authentication test: included policies, modules, account lockouts and runtime availability still matter.

Use `./install.sh --check` or Settings → Diagnostics before your first lock. Fenestra does not change PAM system files during installation, updates or diagnostics. If the check reports a missing/malformed `/etc/pam.d/quickshell`, ask your administrator to repair that service according to your distribution's screen-lock policy. Do not copy shell command lines (`sudo tee ...`, `EOF`, prompts, or Markdown fences) into a PAM file. Quickshell uses `/etc/pam.d` explicitly, so a vendor-only service may need an administrator-managed file or symlink in that directory. Repairing a malformed local service is essential.

For a standard Arch Linux setup using the distro's normal login authentication policy (as Arch's swaylock package does), a minimal service can use the following **file contents**. This is not a shell command; use `sudoedit /etc/pam.d/quickshell` after backing up any existing custom policy, and review it against your installation first.

```pam
#%PAM-1.0
auth include login
```

Keep distribution-specific/custom authentication, smartcard, fingerprint or MFA policies if you use them; do not blindly replace them with a weaker stack. The current lock UI supports a single non-echoing password prompt. Additional prompts are rejected with an explicit error and never unlock the session. Quickshell resolves the current process user and runs its configured PAM authentication method.

Before testing on a desktop, confirm that you can log into a separate TTY with your own credentials and that recovery is available; prefer an isolated compositor session. A wrong password or PAM failure must leave an already locked session locked. If locked out, use your authenticated TTY to repair the PAM configuration, then retry; consult your compositor's documented recovery process if the locker itself has failed. Do not kill or bypass an active locker as a normal recovery method.

## Greeter polkit rule

`greeter/50-greeter.rules` allows user `greeter` to perform these login1 actions without password authentication:

- `org.freedesktop.login1.reboot`
- `org.freedesktop.login1.reboot-multiple-sessions`
- `org.freedesktop.login1.power-off`
- `org.freedesktop.login1.power-off-multiple-sessions`

This includes `*-multiple-sessions` actions, so greeter can reboot/power off even when other sessions are active. Review the rule before installing on multi-user or security-sensitive systems.

### Workspace indicators

Choose **Settings → Bar → Workspace indicators**. The previews show one occupied,
selected, and empty workspace. **Pills** retains the original numbered chips. **Beads**
uses an elongated active bead, filled occupied beads and hollow empty ones. **Tabs**
keeps the numbers and highlights the selected tab at its inside edge. All modes follow
the active compositor’s window/workspace events and workspace identities; changing appearance never moves a window.
The selection (`workspaceStyle` in `bar-config.json`) works at all four bar edges and is
included in settings exports and profiles. Older settings default to `pills`.

The active workspace marker flows between stable hit targets on every bar edge. The
leading and trailing edges settle independently, including during rapid reversals.
The existing interface-animation switch also disables workspace motion.
