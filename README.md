<p align="center">
  <img src=".github/assets/banner.svg" alt="Fenestra — a Quickshell desktop for Niri and Hyprland" width="100%">
</p>

<p align="center">
  <b>A glassy Wayland desktop shell for <a href="https://github.com/YaLTeR/niri">Niri</a> and <a href="https://github.com/hyprwm/Hyprland">Hyprland</a>, built on <a href="https://quickshell.outfoxxed.me/">Quickshell</a>.</b><br>
  A configurable bar, keyboard-first launcher, and Control Center with three distinct styles.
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

## Fenestra 0.2.0

[Latest release](https://github.com/ukurnnn/fenestra/releases/latest) · [Changelog](CHANGELOG.md) · [Update and rollback, keyboard commands, audit and roadmap](docs/FENESTRA-2.md)

The 0.2.0 release incorporates the completed Fenestra 2.0 roadmap milestone; the release number follows the existing 0.1.0 tag.

| Glass | Material UI | Classic |
| --- | --- | --- |
| [![Glass Layout Studio](docs/screenshots/glass.png)](docs/screenshots/glass.png) | [![Material UI Layout Studio](docs/screenshots/material.png)](docs/screenshots/material.png) | [![Classic Layout Studio](docs/screenshots/classic.png)](docs/screenshots/classic.png) |

Full displays from a separate Niri-glass session with Kitty running Git, Layout Studio open and a live countdown. The older showcase below includes sample content.

## 📸 Gallery

[![Fenestra desktop with workspace bar, top dock, clock and resource-monitor widgets](docs/screenshots/showcase/fenestra-desktop.webp)](docs/screenshots/showcase/fenestra-desktop.webp)

*Desktop overview · workspaces, dock and desktop widgets*

### Everyday tools

[![Keyboard-first launcher with sample apps and search shortcuts](docs/screenshots/showcase/fenestra-launcher.webp)](docs/screenshots/showcase/fenestra-launcher.webp)

*Launcher · search apps, windows and more from the keyboard*

<table>
<tr><th width="50%">Calendar</th><th width="50%">Notifications</th></tr>
<tr>
<td align="center" valign="middle"><a href="docs/screenshots/showcase/fenestra-calendar.webp"><img src="docs/screenshots/showcase/fenestra-calendar.webp" alt="Calendar popup with month navigation and demo forecast" width="100%"></a></td>
<td align="center" valign="middle"><a href="docs/screenshots/showcase/fenestra-notifications.webp"><img src="docs/screenshots/showcase/fenestra-notifications.webp" alt="Notification center with grouped demo notifications" width="100%"></a></td>
</tr>
</table>

| Bar layout | Fonts |
| :---: | :---: |
| [![Control Center page for configuring bar layout and modules](docs/screenshots/showcase/fenestra-bar.webp)](docs/screenshots/showcase/fenestra-bar.webp) | [![Control Center font and interface scaling settings](docs/screenshots/showcase/fenestra-fonts.webp)](docs/screenshots/showcase/fenestra-fonts.webp) |

### Four-edge bar placement

| Left Dynamic Island · Bead workspaces | Bottom Dynamic Island · Tab workspaces |
| :---: | :---: |
| [![Vertical status bar at the left edge](docs/screenshots/showcase/fenestra-bar-left.webp)](docs/screenshots/showcase/fenestra-bar-left.webp) | [![Bottom status bar and desktop layout diagram](docs/screenshots/showcase/fenestra-bar-bottom.webp)](docs/screenshots/showcase/fenestra-bar-bottom.webp) |

Full-display captures (1920 × 1080) from an isolated virtual Niri session with demo background and system data. Dynamic Island attaches to any edge; workspace indicators offer Pills, Beads and Tabs.

### Automation, extensions and monitor placement

| Automation rules | Declarative widgets | Monitor profiles |
| :---: | :---: | :---: |
| [![Automation rule editor with active DND](docs/screenshots/showcase/fenestra-automation.webp)](docs/screenshots/showcase/fenestra-automation.webp) | [![Extension cards in Control Center and on the desktop](docs/screenshots/showcase/fenestra-extension-widgets.webp)](docs/screenshots/showcase/fenestra-extension-widgets.webp) | [![Per-output bar settings on the selected monitor](docs/screenshots/showcase/fenestra-monitor-profiles.webp)](docs/screenshots/showcase/fenestra-monitor-profiles.webp) |

Uncropped 1920 × 1080 captures from a private Niri display with synthetic data. Independent mixed-scale output assignment and unplug/return were also tested with two headless Sway outputs.

### Three interface styles

| Glass | Material UI | Classic |
| :---: | :---: | :---: |
| [![Control Center in Glass style](docs/screenshots/showcase/fenestra-glass.webp)](docs/screenshots/showcase/fenestra-glass.webp) | [![Control Center in Material UI style](docs/screenshots/showcase/fenestra-material.webp)](docs/screenshots/showcase/fenestra-material.webp) | [![Control Center in Classic style](docs/screenshots/showcase/fenestra-classic.webp)](docs/screenshots/showcase/fenestra-classic.webp) |
| Translucent panels with adjustable highlights | Palette-aware tonal cards and pill controls | Solid, compact surfaces |

Switch in **Control Center → Theme → Colors**, or run `qs ipc call style set <style>` with `glass`, `material`, or `classic`.

[Glass](docs/CONFIGURATION.md#liquid-glass), Material UI and Classic do not require a patched compositor. Blur depends on compositor support and layer rules. Bending live windows behind Control Center is a separate, [Niri-only refraction experiment](docs/CONFIGURATION.md#optional-control-center-refraction).

<sub>Captured at 1920 × 1080 from a full-screen, isolated Niri 26.04 session running Quickshell 0.3.2. These are whole-display screenshots, not cropped UI mockups. App entries, notifications and weather are demo data. The optional Niri-glass patch is not used. Click a screenshot to view it full-size.</sub>

[Roadmap checkpoint and known limits](docs/ROADMAP-STATUS.md) · [Studio presets](docs/STUDIO-PRESETS.md)

## ✨ Features

- **Dynamic Island** shows an interactive countdown, connected devices, and real long-running shell operations. Try `qs ipc call timer start 300`.
- **Clipboard** supports per-record pins, masked previews, optional filtered collection and confirmed cleanup. See [launcher and clipboard](docs/LAUNCHER-CLIPBOARD.md). Start a launcher query with `@` to include history.
- **Profiles and sessions** include four presets, saved configurations, an interactive preview/restore planner, and opt-in focus rules. See [Profiles & sessions](docs/PROFILES-SESSIONS.md).
- **Automation** provides opt-in temporary shell scenarios by app, workspace, monitor or time, with priority, preview, pause and manual override. See [automation rules](docs/AUTOMATION.md).
- **Extensible widgets**: permissioned local JSON manifests provide launcher aliases and five built-in card renderers for the Widgets page or desktop. See [extension API and examples](docs/EXTENSIONS.md).
- **Performance**: [repeatable private benchmark matrix and overlay lifecycle verification](docs/PERFORMANCE.md), with raw CPU/RSS/PSS and readiness records and explicit renderer/load limits.
- **Maintenance** includes [diagnostics, clean startup and reversible updates](docs/DIAGNOSTICS.md). The Python helpers require Python 3.10+ and Linux. Updates also require GNU `mv --exchange --no-copy` and filesystem support for atomic exchange.

- **🧩 Bar**: top, bottom, left or right; islands, dynamic island, monolithic and full-edge styles; configurable modules (workspaces, window, MPRIS, clock, volume, system monitor, updates, layout, network, tray, power)
- **🚀 Launcher**: keyboard-driven search for windows, apps and clipboard history, calculator, unit conversion, and direct navigation to Control Center settings with `:`
- **🎛 Control Center**: pages for network, audio, display, notifications, bar, dock, widgets, fonts, Pacman and Fenestra updates, colors, power, capture, profiles, extensions, automation and diagnostics; settings search (`Ctrl+F`)
- **🎨 Theming**: [Liquid Glass](docs/CONFIGURATION.md#liquid-glass) (shader highlights, rounded edges and optional compositor blur), classic, Material UI; Matugen palettes, colors from your wallpaper
- **🔊 Audio & media**: [PipeWire application playback/recording mixers and device selection](docs/CAPTURE-AUDIO.md), headphone battery, MPRIS popup, Cava visualizer, OSD
- **🔔 Notifications**: popups and history grouped by app; per-app muting, manual and scheduled DND, editable focus rules and private banners
- **🖥 Desktop**: dock on any edge, draggable desktop widgets (clocks, stat rings, graphs), lock screen (`WlSessionLock` + PAM), screenshots and screen recording
- **🌐 System**: Wi-Fi via NetworkManager, Bluetooth, brightness, power profiles, package updates, calendar, weather (wttr.in, no API key), config guard for broken JSON
- **Extensions v1**: [explicitly enabled declarative launcher aliases](docs/EXTENSIONS.md), with no loading of untrusted QML or executable code.
- **Capture Hub**: [screen/window/region screenshots, silent recording, preview and copy](docs/CAPTURE-AUDIO.md).

### Dock controls

Enable the dock under **Control Center → Dock** or **Layout Studio**. Move the pointer to the center of the chosen edge. By default the dock follows focus; [choose separate outputs and monitor profiles for the bar and dock](docs/MONITOR-PLACEMENT.md) to pin either one. If the dock and status bar share an edge, use the reveal strip on the inner side of the bar. With no available pins the dock opens the launcher. Pinning an app enables the dock. Left-click a pinned app to launch it or cycle its matching windows on the active compositor. Middle-click starts another instance if the app supports it. Drag pins to reorder them.

## 📦 Install

Start from a terminal in your **Niri or Hyprland** desktop session. You need one compositor, not both. The normal install does not switch your compositor, edit its keybinds, replace a wallpaper or install a login manager.

```bash
git clone https://github.com/ukurnnn/fenestra.git "$HOME/src/fenestra"
cd "$HOME/src/fenestra"
./install.sh --check     # check the session environment and optional dependencies
./install.sh             # interactive terminal setup; choose copy or link
# or: ./install.sh --deps --copy  # recommended for an independent config
qs                      # launch inside that session
```

Both compositors use the same `shell/` and settings in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell`. Keep the Git checkout outside that directory. For autostart, shortcuts and what changes when switching sessions, see [compositor setup](docs/COMPOSITORS.md).

Already installed? For a copied default configuration, open **Control Center → Fenestra updates → Update Fenestra** and confirm the displayed revision. The shell checks the new launch and keeps a recovery copy. For older or linked installations, use `./install.sh --update` after stopping Quickshell, or update your linked checkout with Git. See [update and rollback](docs/FENESTRA-2.md#update-and-rollback).

<details>
<summary><b>Installer options</b></summary>

```bash
./install.sh --print-deps                 # show dependency groups
./install.sh --check                      # read-only runtime feature report
./install.sh --deps --copy --dry-run --yes # preview only
./install.sh --update                     # stopped shell, default config path
./install.sh --plain --check              # ASCII / no ANSI color
./install.sh --deps                       # install dependencies
./install.sh --link                       # symlink repo -> ~/.config/quickshell
./install.sh --copy                       # copy repo -> ~/.config/quickshell
./install.sh --deps --link --yes          # non-interactive where safe
./install.sh --aur-helper paru --deps     # choose AUR helper
./install.sh --greeter                    # install greetd greeter (sudo, system-wide)
```

`--link`/`--copy` back up an existing target first; for updates use `--update` to preserve settings. `--all` is the legacy shortcut for `--deps --link`. Auto-install targets **Arch Linux**; elsewhere run `--print-deps` and install manually. A custom `--target` is a QML location only; runtime settings still use `$XDG_CONFIG_HOME/quickshell`.

</details>

<details>
<summary><b>Dependencies</b></summary>

```bash
./install.sh --print-deps   # current Arch package groups, including alternatives
./install.sh --check        # which features are available on this machine
# Optional wallpaper backends: use your existing awww/swww or Waypaper setup.
```

Missing tools are detected at runtime, and you get one notification listing what to install.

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

Most settings live in the Control Center. They are stored as JSON in `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/`, with defaults in `*.default.json`. On start, `ConfigGuard` validates them: broken files are backed up as `<name>.bak` and reset.

| File | Controls |
|---|---|
| `bar-config.json` | Bar style, module order & visibility, compact mode, display and per-monitor edge/visibility |
| `dock-config.json` | Dock on/off, icon size, edge, pins, display and per-monitor placement |
| `widget-config.json` | Desktop widget styles, positions, scale |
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

Settings backups from Control Center use `tools/settings-backup.py`.

## 🔐 Greeter (optional)

The optional Fenestra greeter is a separate login screen. Keep your existing display manager if you only want the shell. The login screen can run on Niri or on Hyprland with Lua config support (0.55+); the desktop you choose at login is independent of that choice. `GREETER_COMPOSITOR=auto` (the default) uses Niri if installed, otherwise Hyprland. Set it to `niri` or `hyprland` in the greeter launch environment to choose a host explicitly.

```bash
./install.sh --greeter              # or: cd greeter && ./deploy.sh --install
cd greeter && ./deploy.sh --uninstall
```

It installs into `/etc/xdg/quickshell/greeter/` plus a polkit rule that lets the `greeter` user reboot and power off (review `*-multiple-sessions` on multi-user systems). It does **not** enable `greetd`; the script prints enable and rollback steps.

## 🩺 Troubleshooting

- **Workspaces empty but panels open**: launch Quickshell from the compositor session, then check [backend detection](docs/COMPOSITORS.md#how-the-backend-is-chosen). Installing a second compositor is not the fix.
- **Squares instead of icons**: install JetBrainsMono Nerd Font and an emoji font, then restart Quickshell.
- **No audio devices**: check that PipeWire/WirePlumber user services run.
- **No network info**: check `NetworkManager` and `nmcli`.
- **Empty clipboard history**: configure a [clipboard watcher](docs/LAUNCHER-CLIPBOARD.md#clipboard-manager). The optional thumbnail feature needs python-pillow.
- **Screenshots/recording fail**: install `grim` + `slurp`, and `wf-recorder` or `wl-screenrec`.
- **Wallpaper colors not applied**: check the active awww/swww state, or Waypaper if no live daemon is present, and that `matugen` is installed.
- **Lock screen**: needs a PAM service at `/etc/pam.d/quickshell`. Keep a TTY handy while testing.

## 🗑 Uninstall

Stop your Fenestra instance and remove its autostart entry. Move the configuration out of the way first. This also works for a linked installation: it moves the link, not the checkout it points to.

```bash
config="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
backup="$config.before-uninstall.$(date +%Y%m%d-%H%M%S)"
[[ ! -e "$backup" && ! -L "$backup" ]] && mv -T -- "$config" "$backup"
```

This preserves your state and cache. If you also installed the optional greeter, run `./greeter/deploy.sh --uninstall` from the checkout and follow its instructions for your display manager.

## 🤝 Contributing

Repo layout, how to add a Control Center page or bar module, tested versions: **[docs/CONTRIBUTING.md](docs/CONTRIBUTING.md)**.

Changes: [CHANGELOG.md](CHANGELOG.md) · Security reports: [SECURITY.md](SECURITY.md)

## 💜 Credits

[Quickshell](https://quickshell.outfoxxed.me/) · [Niri](https://github.com/YaLTeR/niri) · [Hyprland](https://github.com/hyprwm/Hyprland) · [Matugen](https://github.com/InioX/matugen) · [Catppuccin](https://github.com/catppuccin) for the palette inspiration

## 📄 License

[MIT](LICENSE)
