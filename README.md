<p align="center">
  <img src=".github/assets/banner.svg" alt="Fenestra — a Quickshell desktop for Niri and Hyprland" width="100%">
</p>

<p align="center">
  <b>A glassy Wayland desktop shell for <a href="https://github.com/YaLTeR/niri">Niri</a> and <a href="https://github.com/hyprwm/Hyprland">Hyprland</a>, built on <a href="https://quickshell.outfoxxed.me/">Quickshell</a>.</b><br>
  A configurable bar, keyboard-first launcher, and a Settings panel with three distinct styles.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Quickshell-QML-cba6f7?style=for-the-badge&logo=qt&logoColor=white&labelColor=1e1e2e" alt="Quickshell / QML">
  <img src="https://img.shields.io/badge/Wayland-Niri_%2F_Hyprland-89b4fa?style=for-the-badge&logo=wayland&logoColor=white&labelColor=1e1e2e" alt="Niri or Hyprland">
  <img src="https://img.shields.io/badge/Arch-ready-f9e2af?style=for-the-badge&logo=archlinux&logoColor=white&labelColor=1e1e2e" alt="Arch Linux">
  <a href="https://github.com/ukurnnn/fenestra/actions/workflows/lint.yml"><img src="https://img.shields.io/github/actions/workflow/status/ukurnnn/fenestra/lint.yml?branch=master&style=for-the-badge&label=lint&labelColor=1e1e2e&color=a6e3a1" alt="Lint"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/ukurnnn/fenestra?style=for-the-badge&labelColor=1e1e2e&color=f5c2e7" alt="MIT License"></a>
</p>

<p align="center">
  <a href="#-install">Install</a> •
  <a href="#-gallery">Gallery</a> •
  <a href="#-features">Features</a> •
  <a href="#%EF%B8%8F-keybinds">Keybinds</a> •
  <a href="#-configuration">Configuration</a> •
  <a href="#-troubleshooting">Troubleshooting</a>
</p>

<p align="center"><sub><i>Fenestra</i> is Latin for “window”. Formerly <i>zabava</i>; old settings backups still import.</sub></p>

---

## Fenestra 0.5.0

[Latest release](https://github.com/ukurnnn/fenestra/releases/latest) · [Changelog](CHANGELOG.md) · [Update and rollback, keyboard commands, audit and roadmap](docs/FENESTRA-2.md)

Fenestra 0.5.0 reorganizes Settings and loads its navigation and pages on first use. Hidden bar meters skip animations, and reopening an audio panel reuses fresh headset readings. Updates now carry forward the recovery copies created before importing or resetting settings.

Glass supports [optional native refraction on compatible Niri builds](integrations/niri/README.md). Standard Niri and Hyprland keep the existing Glass rendering path. Material UI and Classic work without the optional compositor changes.

Explore [Wallpaper Studio](docs/WALLPAPERS.md): a native animated gallery, search, favorites, transitions and a Matugen desktop preview. Opt in to [application themes](docs/APP-THEMES.md) for Kitty, GTK 3/4, Neovim and supported browsers. Settings navigation, dock ordering, widget placement, audio, popups and the optional greetd screen have been refined; bar popups no longer block clicks on unrelated windows. All three interface styles are preserved.

## 📸 Gallery

[![Fenestra desktop with a dock, desktop clock and the Lake palette](docs/screenshots/v050/desktop.webp)](docs/screenshots/v050/desktop.webp)

*Fenestra 0.5.0 desktop · adaptive wallpaper colors, desktop clock and dock.* Click the frames for their full-resolution captures.

### Three interface styles

| Glass | Material UI | Classic |
| :---: | :---: | :---: |
| [![Glass settings](docs/screenshots/v050/colors-glass.webp)](docs/screenshots/v050/colors-glass.webp) | [![Material settings](docs/screenshots/v050/colors-material.webp)](docs/screenshots/v050/colors-material.webp) | [![Classic settings](docs/screenshots/v050/colors-classic.webp)](docs/screenshots/v050/colors-classic.webp) |

Glass, Material UI and Classic share the same controls. Switch under **Settings → Appearance → Colors**, or use `qs ipc call style set <style>` (`glass`, `material`, `classic`). A patched compositor is not required. [Optional live-window refraction](docs/CONFIGURATION.md#optional-control-center-refraction) is separate from the Glass style shown here.

### Everyday workspace

| Launcher 2.0 | Wallpaper Studio |
| :---: | :---: |
| [![Keyboard launcher](docs/screenshots/v050/launcher.webp)](docs/screenshots/v050/launcher.webp) | [![Wallpaper gallery and palette preview](docs/screenshots/v050/wallpaper-studio.webp)](docs/screenshots/v050/wallpaper-studio.webp) |

| Layout Studio 2.0 | Dock 2.0 |
| :---: | :---: |
| [![Interactive workspace map and placement settings](docs/screenshots/v050/layout-studio.webp)](docs/screenshots/v050/layout-studio.webp) | [![Dock position and magnification settings](docs/screenshots/v050/dock-settings.webp)](docs/screenshots/v050/dock-settings.webp) |

| Matugen app theme sync | Bar layout |
| :---: | :---: |
| [![Individual application theme exports and sync controls](docs/screenshots/v050/app-themes.webp)](docs/screenshots/v050/app-themes.webp) | [![Bar positioning and layout settings](docs/screenshots/v050/bar.webp)](docs/screenshots/v050/bar.webp) |

### Greeter + Lock Screen 2.0

| Glass greeter | Glass lock screen |
| :---: | :---: |
| [![Greeter with username, password and session controls](docs/screenshots/v050/g-glass-1280x720-1.webp)](docs/screenshots/v050/g-glass-1280x720-1.webp) | [![Secure lock screen with time and password field](docs/screenshots/v050/l-glass-1280x720-1.webp)](docs/screenshots/v050/l-glass-1280x720-1.webp) |

| Light Material greeter | Light Material lock screen |
| :---: | :---: |
| [![Material greeter at fractional scale](docs/screenshots/v050/g-material-1600x900-1.25.webp)](docs/screenshots/v050/g-material-1600x900-1.25.webp) | [![Material lock screen at fractional scale](docs/screenshots/v050/l-material-1600x900-1.25.webp)](docs/screenshots/v050/l-material-1600x900-1.25.webp) |

<details>
<summary>More desktop controls and earlier showcase</summary>

| Widgets | Typography |
| :---: | :---: |
| [![Widget configuration](docs/screenshots/v050/widgets.webp)](docs/screenshots/v050/widgets.webp) | [![Font selection and scaling](docs/screenshots/v050/fonts.webp)](docs/screenshots/v050/fonts.webp) |

The [earlier showcase](docs/screenshots/README.md#earlier-showcase) preserves the older player, notifications, calendar, side-rail and extension shots.

</details>

[Hyprland gallery](docs/COMPOSITOR-VALIDATION.md#hyprland-1920--1080) · [Capture notes and artwork credits](docs/screenshots/README.md)

[Roadmap checkpoint and known limits](docs/ROADMAP-STATUS.md) · [Studio presets](docs/STUDIO-PRESETS.md)

## ✨ Features

- **Dynamic Island** shows an interactive countdown, connected devices, and real long-running shell operations. Try `qs ipc call timer start 300`.
- **Clipboard** supports per-record pins, masked previews, optional filtered collection and confirmed cleanup. See [launcher and clipboard](docs/LAUNCHER-CLIPBOARD.md). Start a query with `@` for history or opt in to combined results through `>`. Use `/` to manage file search folders.
- **Profiles and sessions** include four presets, saved configurations, an interactive preview/restore planner, and opt-in focus rules. See [Profiles & sessions](docs/PROFILES-SESSIONS.md).
- **Automation** provides opt-in temporary shell scenarios by app, workspace, monitor or time, with priority, preview, pause and manual override. See [automation rules](docs/AUTOMATION.md).
- **Extensible widgets**: permissioned local JSON manifests provide launcher aliases and five built-in card renderers for the Widgets page or desktop. See [extension API and examples](docs/EXTENSIONS.md).
- **Performance**: [repeatable private benchmark matrix and overlay lifecycle verification](docs/PERFORMANCE.md), with raw CPU/RSS/PSS and readiness records and explicit renderer/load limits.
- **Maintenance** includes [diagnostics, clean startup and reversible updates](docs/DIAGNOSTICS.md). The Python helpers require Python 3.10+ and Linux. Updates also require GNU `mv --exchange --no-copy` and filesystem support for atomic exchange.

- **🧩 Bar**: top, bottom, left or right; islands, dynamic island, monolithic and full-edge styles; configurable modules (workspaces, window, MPRIS, clock, volume, system monitor, updates, layout, network, tray, power)
- **🚀 Launcher**: keyboard-driven search for windows, apps and clipboard history, calculator, unit conversion, and direct navigation to Settings with `:`
- **🎛 Settings**: pages for network, audio, display, notifications, bar, dock, widgets, fonts, Pacman and Fenestra updates, colors, power, capture, profiles, extensions, automation and diagnostics; settings search (`Ctrl+F`)
- **🎨 Theming**: [Liquid Glass](docs/CONFIGURATION.md#liquid-glass) (shader highlights, rounded edges and optional compositor blur), classic, Material UI; Matugen palettes, colors from your wallpaper; [opt-in app color sync](docs/APP-THEMES.md) for Kitty, GTK, Neovim and browser theme exports
- **Wallpaper picker**: [animated local gallery](docs/WALLPAPERS.md), search, favorites, palette preview and explicit wallpaper application over an existing awww/swww daemon. Open with `qs ipc call wallpaper toggle`; Super+W is opt-in.
- **🔊 Audio & media**: [PipeWire application playback/recording mixers and device selection](docs/CAPTURE-AUDIO.md), headphone battery, MPRIS popup, Cava visualizer, OSD
- **🔔 Notifications**: popups and history grouped by app; per-app muting, manual and scheduled DND, editable focus rules and private banners
- **🖥 Desktop**: dock on any edge, draggable desktop widgets (clocks, stat rings, graphs) with [optional grid alignment and Layout Studio](docs/FENESTRA-NEXT.md#whats-included), lock screen (`WlSessionLock` + PAM), screenshots and screen recording
- **🌐 System**: Wi-Fi via NetworkManager, Bluetooth, brightness, power profiles, package updates, calendar, weather (wttr.in, no API key), config guard for broken JSON
- **Extensions v1**: [explicitly enabled declarative launcher aliases](docs/EXTENSIONS.md), with no loading of untrusted QML or executable code.
- **Capture Hub**: [screen/window/region screenshots, silent recording, preview and copy](docs/CAPTURE-AUDIO.md).

### Dock controls

Enable the dock under **Settings → Dock** or **Layout Studio**. Move the pointer to the center of the chosen edge. By default the dock follows focus. [Set up independent displays in Layout Studio](docs/MONITOR-PLACEMENT.md) to add another dock, bar, Dynamic Island or widget layout. If the dock and status bar share an edge, use the reveal strip on the inner side of the bar. With no available pins the dock opens the launcher. Pinning an app enables the dock. Left-click a pinned app to launch it or cycle its matching windows on the active compositor. Middle-click starts another instance if the app supports it. Drag pins to reorder them.

## 📦 Install

**Fenestra Installer 2.1** runs in a UTF-8 terminal with Bash and Python 3.10+. Start as your desktop user in **Niri or Hyprland**. The wizard detects the current session from its environment. Keep the checkout outside your Quickshell configuration directory.

```bash
git clone https://github.com/ukurnnn/fenestra.git "$HOME/src/fenestra"
cd "$HOME/src/fenestra"
./install.sh --check     # local prerequisites
./install.sh             # English / Русский
./fenestra doctor        # offline diagnostics from this checkout
qs                       # start once, unless you chose Start and verify
```

Use **↑ ↓** to move, **Space** to toggle, **Enter** to continue and **←** to go back. On the review page, **D** shows the full file list and package commands. **A** applies the reviewed plan. **Q** cancels before application. Use `--plain` for line-based setup, or pass explicit actions for scripts.

<details>
<summary><b>See the installer in a private terminal session</b></summary>

![Welcome and language selection](docs/screenshots/installer-welcome.png)
![Optional modules and example service states](docs/screenshots/installer-modules.png)
![Review of a copy and two missing packages](docs/screenshots/installer-plan.png)

These Installer 2.0 terminal captures use fixture package and session data.

</details>

Both compositors use the same `shell/` and settings in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell`. Keep the Git checkout outside that directory. For autostart, shortcuts and what changes when switching sessions, see [compositor setup](docs/COMPOSITORS.md).

### Choose what to install

```bash
./install.sh --copy --modules base --dry-run
./install.sh --copy --modules base
./install.sh --modules pipewire,bluetooth,network --dry-run
./install.sh --modules wallpaper,matugen,apps --dry-run
./install.sh --keybinds --integration --compositor niri --dry-run
```

`base` covers the desktop runtime, helpers and fonts. Add any of `pipewire`, `bluetooth`, `network`, `wallpaper`, `matugen`, `apps` or `greeter`. Selecting a module alone plans its dependencies. The Greeter module also requests system deployment. A standalone `--copy` or `--link` skips package installation.

On Arch the preview shows installed providers, missing packages and Pacman's local transaction, including dependencies. Inspect the final package-manager prompt, especially for replacements, package hooks and AUR builds. An AUR helper may resolve further dependencies or request privileges. Use `--no-aur` to skip it. On other distributions install the listed equivalents manually.

**Separate consent** is required for the system Greeter, keybindings and compositor startup. For batch runs, pair each requested action with its own `--confirm-greeter`, `--confirm-keybinds` or `--confirm-integration`. `--yes` alone cannot grant these permissions. The installer writes optional KDL or Lua snippets under `$XDG_CONFIG_HOME/fenestra/integrations/`. Check your existing shortcuts and startup entries before merging them by hand. It leaves compositor configs, services, wallpaper and PAM alone.

The review includes SHA-256 digests of the installer, selected shell release or recovery files, snippet inputs and Greeter payload. The installer verifies the inputs again after confirmation and checks staged copies before publication. If the checkout changes, preview the new plan. Settings and profiles are preserved separately. A linked installation continues to follow subsequent checkout edits.

### Update and recover

From a separate, up-to-date checkout, stop the installed Quickshell first. Use the actual snapshot name printed by the update in place of `fenestra-recovery-EXAMPLE`.

```bash
./install.sh --update --dry-run
./install.sh --update --verify-launch
# Stop the shell before a rollback too.
./install.sh --rollback fenestra-recovery-EXAMPLE --dry-run
./install.sh --rollback fenestra-recovery-EXAMPLE
```

The default XDG target uses a shared updater lock and atomic directory exchange with GNU `mv --exchange --no-copy`. Settings, profiles and pre-import backups carry over. The entire previous tree, including local edits, stays in the recovery directory. Rollback swaps both trees again. Keep the original checkout for a linked installation. A repeated `--copy` on a recognized default install uses the update path. Update a link in its own checkout with Git, or use a different checkout to migrate it to a copy.

`--verify-launch` explicitly starts Quickshell and checks two IPC replies. Success leaves it running. A failed launch after an exchange restores the previous tree, ready to start manually. A fresh install has no previous tree. Omit the flag for an offline file exchange. Package transactions, snippets and Greeter deployment are separate from shell rollback. For an installed copy you can also use **Settings → Fenestra updates → Update Fenestra**. See [recovery details](docs/FENESTRA-2.md#update-and-rollback).

<details>
<summary><b>Installer options</b></summary>

```bash
./install.sh --print-deps                 # show dependency groups
./install.sh --check                      # read-only runtime feature report
./install.sh --deps --copy --dry-run --yes # preview only
./install.sh --update                     # stopped shell, default config path
./install.sh --plain --check              # ASCII / no ANSI color
./install.sh --deps                       # legacy broad desktop dependency bundle
./install.sh --link                       # symlink repo -> ~/.config/quickshell
./install.sh --copy                       # copy repo -> ~/.config/quickshell
./install.sh --deps --link --yes          # skip Fenestra prompts; pacman still confirms
./install.sh --aur-helper paru --deps     # choose AUR helper
./install.sh --greeter                    # install greetd greeter (sudo, system-wide)
```

Unrecognized directories and occupied snippet paths block installation. Replacing a custom target symlink preserves the link itself beside the target. `--all` is the legacy shortcut for `--deps --link`. A custom `--target` changes the QML location only. Runtime settings still use `$XDG_CONFIG_HOME/quickshell`.

</details>

<details>
<summary><b>Dependencies</b></summary>

```bash
./install.sh --print-deps   # current Arch package groups, including alternatives
./install.sh --check        # which features are available on this machine
# Optional wallpaper picker: keep your existing running awww or swww daemon.
# Matugen can also read a saved Waypaper selection without a wallpaper daemon.
```

On Arch, Bluetooth needs both `bluez-utils` (the `bluetoothctl` client) and `bluez` (the daemon).
Fenestra does not enable Bluetooth or switch audio servers. The native mixer uses PipeWire audio devices; missing `wpctl` (WirePlumber) or `pactl` (libpulse) is a separate issue. The installer preserves an existing PulseAudio server or PipeWire session manager.

For a fresh desktop, `./install.sh --apps --dry-run` previews **kitty** (terminal), **Thunar** (files) and **swayimg** (images). Run `./install.sh --apps` to fill missing roles. For an existing terminal without a direct Pacman-updater launcher, it offers `xdg-terminal-exec` instead of installing another emulator. No browser is added or desktop defaults set. This bundle is separate from `--deps`, `--all`, and shell updates. See the [dependency and service checklist](docs/DIAGNOSTICS.md#desktop-dependencies).

</details>

<details>
<summary><b>Manual setup</b></summary>

1. Install dependencies (`./install.sh --print-deps`).
2. Clone anywhere, then `./install.sh --link` (or `--copy`).
3. Make sure `NetworkManager` and the user `pipewire`, `pipewire-pulse`, `wireplumber` services run.
4. Optional clipboard history: use the [filtered collector](docs/LAUNCHER-CLIPBOARD.md#clipboard-manager) instead of a raw cliphist watcher if you want best-effort secret filtering.
5. Launch with `qs`.

</details>

### Optional Niri blur settings

For the `glass` style, keep layer-rule saturation at `1.0` (higher values tint the wallpaper):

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

## ⌨️ Keybinds

Use the same Quickshell IPC commands in your shortcuts on either compositor. For **Hyprland**, use the [Lua autostart and keybind example](integrations/hyprland/fenestra.lua). For **Niri**, merge the following into your `binds` block. In either case, check for conflicts with existing shortcuts.

```kdl
binds {
    Mod+A           { spawn "qs" "ipc" "call" "controlcenter" "toggle"; }
    Mod+Space       { spawn "qs" "ipc" "call" "launcher" "toggle"; }
    Mod+V           { spawn "qs" "ipc" "call" "clipboard" "toggle"; }
    Mod+Shift+N     { spawn "qs" "ipc" "call" "notifications" "open"; }
    Mod+Shift+D     { spawn "qs" "ipc" "call" "dnd" "toggle"; }
    Mod+Shift+S     { spawn "qs" "ipc" "call" "style" "cycle"; }
    Mod+Alt+L       { spawn "qs" "ipc" "call" "lock" "lock"; }
    Print           { spawn "qs" "ipc" "call" "screenshot" "captureArea"; }
    Mod+Print       { spawn "qs" "ipc" "call" "screenshot" "captureScreen"; }
    Mod+Alt+R       { spawn "qs" "ipc" "call" "screenshot" "recordToggle"; }
}
```

📖 All targets and functions: **[docs/IPC.md](docs/IPC.md)**

## 🔧 Configuration

Most preferences live in the Settings panel. They are stored as JSON in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/`, with defaults in `*.default.json`. On start, `ConfigGuard` validates them: broken files are backed up as `<name>.bak` and reset.

| File | Controls |
|---|---|
| `bar-config.json` | Bar style, module order & visibility, compact mode, display and per-monitor edge/visibility |
| `dock-config.json` | Dock on/off, icon size, edge, pins, display and per-monitor placement |
| `widget-config.json` | Desktop widget styles, positions, scale |
| `monitor-layouts.json` | [Per-display layouts](docs/MONITOR-PLACEMENT.md), notification and keyboard target |
| `font-config.json` | UI font and global scale |
| `ui-style.json` | Interface style and glass tuning |
| `color-presets.json` | Color preset, wallpaper light/dark mode |
| `weather.json` | City and language |
| `screenshot-config.json` | Screenshot/recording folders, notifications |

To reset an area, delete its file and restart Quickshell.

📖 Full field reference: **[docs/CONFIGURATION.md](docs/CONFIGURATION.md)**

## 🧰 Tools

Scripts live in `shell/tools/` and run from the config folder (`~/.config/quickshell`) or from the repo's `shell/` folder:

```bash
python3 tools/first-run.py              # terminal setup: style, bar layout, dock (never overwrites without --force)
python3 tools/profile.py save work      # save current settings as a named profile
python3 tools/profile.py apply work     # switch to it (the shell picks up the change; restart qs if not)
python3 tools/profile.py list
python3 tools/niri-binds.py --mod Super # print a Niri binds block for the IPC keybinds
```

Backups from the Settings panel use `tools/settings-backup.py`.

## 🔐 Greeter (optional)

The optional Fenestra greeter is a separate login screen. Keep your existing display manager if you only want the shell. The login screen can run on Niri or on Hyprland with Lua config support (0.55+); the desktop you choose at login is independent of that choice. `GREETER_COMPOSITOR=auto` (the default) uses Niri if installed, otherwise Hyprland. Set it to `niri` or `hyprland` in the greeter launch environment to choose a host explicitly.

```bash
./install.sh --modules greeter --dry-run  # include the greetd package
./install.sh --greeter --dry-run         # inspect both system paths without sudo
./install.sh --greeter                   # install, migrate or update an existing Greeter
./greeter/deploy.sh --history            # list backups and interrupted work
```

The installer checks the contents and owners of `/etc/xdg/quickshell/greeter/` and its Polkit rule before replacing either. The rule lets `greeter` reboot and power off even with multiple active sessions. Unknown files and links block migration. Each change backs up both destinations and leaves display managers alone. See the [Greeter guide](greeter/README.md) and [TTY recovery steps](greeter/README.md#recover-from-a-tty) before switching managers.

## 🩺 Troubleshooting

Run `fenestra doctor` or `fenestra doctor --json`. A default installation adds a command link in `~/.local/bin` when the name is free. Use `./fenestra doctor` from the checkout if the directory is outside `PATH`, the name is occupied or you rolled back to an older release. The [local report](docs/DIAGNOSTICS.md) checks versions, session sockets, dependencies, known settings and potential conflicts without opening IPC or sending data.

- **Workspaces empty but panels open**: launch Quickshell from the compositor session, then check [backend detection](docs/COMPOSITORS.md#how-the-backend-is-chosen). Installing a second compositor is not the fix.
- **Squares instead of icons**: install JetBrainsMono Nerd Font and an emoji font, then restart Quickshell.
- **No audio devices**: run `wpctl status` in the session that started Fenestra. A separate nested session can lack access to your host’s audio even when all packages are installed.
- **No Bluetooth devices**: distinguish a missing client, a stopped/missing BlueZ service and absent hardware. See the [checklist](docs/DIAGNOSTICS.md#desktop-dependencies).
- **No network info**: check `NetworkManager` and `nmcli`.
- **Empty clipboard history**: configure a [clipboard watcher](docs/LAUNCHER-CLIPBOARD.md#clipboard-manager). The optional thumbnail feature needs python-pillow.
- **Screenshots/recording fail**: install `grim` + `slurp`, and `wf-recorder` or `wl-screenrec`.
- **Wallpaper picker cannot apply**: check that an existing awww/swww daemon is running in this Wayland session. See [wallpaper picker](docs/WALLPAPERS.md); Matugen is optional for preview.
- **Wallpaper colors not applied**: check the active awww/swww state, or Waypaper if no live daemon is present, and that `matugen` is installed.
- **Lock screen**: needs a usable `quickshell` PAM service. Run `./install.sh --check` and see [PAM setup and recovery](docs/CONFIGURATION.md#session-lock-and-pam). Keep a tested TTY available while testing; a passing syntax check is not proof that your password works.

## 🗑 Uninstall

Stop your Fenestra instance and remove its autostart entry. Move the configuration out of the way first. This also works for a linked installation: it moves the link, not the checkout it points to.

```bash
config="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
backup="$config.before-uninstall.$(date +%Y%m%d-%H%M%S)"
[[ ! -e "$backup" && ! -L "$backup" ]] && mv -T -- "$config" "$backup"
```

This preserves your state and cache. If you also installed the optional greeter, arrange another login method before running `./greeter/deploy.sh --uninstall` from the checkout.

## 🤝 Contributing

Repo layout, how to add a Settings page or bar module, tested versions: **[docs/CONTRIBUTING.md](docs/CONTRIBUTING.md)**.

Changes: [CHANGELOG.md](CHANGELOG.md) · Security reports: [SECURITY.md](SECURITY.md)

## 💜 Credits

[Quickshell](https://quickshell.outfoxxed.me/) · [Niri](https://github.com/YaLTeR/niri) · [Hyprland](https://github.com/hyprwm/Hyprland) · [Matugen](https://github.com/InioX/matugen) · [Catppuccin](https://github.com/catppuccin) for the palette inspiration

## 📄 License

[MIT](LICENSE)
