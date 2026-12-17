<p align="center">
  <img src=".github/assets/banner.svg" alt="zabava — a glassy Quickshell desktop for Niri" width="100%">
</p>

<p align="center">
  <b>A complete Wayland desktop shell built on <a href="https://quickshell.outfoxxed.me/">Quickshell</a>, made for <a href="https://github.com/YaLTeR/niri">Niri</a>.</b><br>
  It includes a bar, launcher, control center, notifications, media, wallpaper-driven theming and an optional greeter.
</p>

<p align="center">
  <a href="https://github.com/ukurnnn/zabava/actions/workflows/lint.yml"><img src="https://img.shields.io/github/actions/workflow/status/ukurnnn/zabava/lint.yml?branch=master&style=for-the-badge&label=lint&labelColor=1e1e2e&color=a6e3a1" alt="Lint"></a>
  <img src="https://img.shields.io/badge/Quickshell-QML-cba6f7?style=for-the-badge&logo=qt&logoColor=white&labelColor=1e1e2e" alt="Quickshell / QML">
  <img src="https://img.shields.io/badge/compositor-Niri-89b4fa?style=for-the-badge&logo=wayland&logoColor=white&labelColor=1e1e2e" alt="Niri">
  <img src="https://img.shields.io/badge/Arch-ready-f9e2af?style=for-the-badge&logo=archlinux&logoColor=white&labelColor=1e1e2e" alt="Arch Linux">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/ukurnnn/zabava?style=for-the-badge&labelColor=1e1e2e&color=f5c2e7" alt="MIT License"></a>
  <a href="https://github.com/ukurnnn/zabava/stargazers"><img src="https://img.shields.io/github/stars/ukurnnn/zabava?style=for-the-badge&labelColor=1e1e2e&color=fab387" alt="Stars"></a>
</p>

<p align="center">
  <a href="#-features">Features</a> •
  <a href="#-install">Install</a> •
  <a href="#%EF%B8%8F-keybinds--ipc">Keybinds & IPC</a> •
  <a href="#-configuration">Configuration</a> •
  <a href="#-greeter-optional">Greeter</a> •
  <a href="#-troubleshooting">Troubleshooting</a>
</p>

---

## 📸 Screenshots

<!--
  The single biggest upgrade for this README: add 2–3 screenshots.
  Save them as .github/assets/desktop.png, control-center.png and launcher.png,
  then uncomment the block below.

<p align="center"><img src=".github/assets/desktop.png" alt="Desktop with islands bar" width="100%"></p>
<table>
  <tr>
    <td><img src=".github/assets/control-center.png" alt="Control Center"></td>
    <td><img src=".github/assets/launcher.png" alt="App launcher"></td>
  </tr>
</table>
-->

> _Screenshots coming soon._

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

**🧩 Bar**
- Three styles: **islands**, **monolithic** (floating) and **full-width**
- Presets, configurable module order and animated transitions
- Workspaces, MPRIS, clock, volume, system monitor, layout, network, tray, power

**🚀 Launcher**
- Fast search with frecency ranking
- Fully keyboard-driven

**🎛 Control Center**
- Sidebar with pages for network, sound/media, notifications, bar, colors, power and general settings

</td>
<td width="50%" valign="top">

**🔊 Audio & media**
- PipeWire output/input and device switching
- Best-effort headphone battery
- MPRIS player popup and Cava visualizer
- On-screen display (OSD)

**🌐 System**
- Wi-Fi scan / connect via NetworkManager
- Bluetooth, power profiles, caffeine (idle inhibit)
- Notifications with history and DND
- Clipboard history (`cliphist`)
- Calendar and weather (wttr.in, no API key)

**🎨 Theming**
- Matugen palettes, wallpaper-derived themes, custom presets
- Glass UI style

</td>
</tr>
</table>

## 📦 Install

### Quick start (Arch Linux)

```bash
git clone https://github.com/ukurnnn/zabava.git ~/src/zabava
cd ~/src/zabava
./install.sh --all     # install dependencies and symlink to ~/.config/quickshell
qs -c quickshell
```

> [!IMPORTANT]
> Clone to a neutral directory, **not** straight into `~/.config/quickshell`. The installer links or copies it there and backs up any existing config first.

<details>
<summary><b>Installer options</b></summary>

```bash
./install.sh --print-deps                 # show dependency groups
./install.sh --deps                       # install dependencies
./install.sh --link                       # symlink repo -> ~/.config/quickshell
./install.sh --copy                       # copy repo -> ~/.config/quickshell
./install.sh --deps --link --yes          # non-interactive where safe
./install.sh --aur-helper paru --deps     # choose AUR helper
./install.sh --greeter                    # install greetd greeter (sudo, system-wide)
./install.sh --dry-run --all              # preview without changing anything
```

Dependency auto-install targets **Arch Linux** (`pacman` plus `yay`/`paru` for AUR). On other distros, run `--print-deps` and install the equivalents.

</details>

<details>
<summary><b>Manual setup</b></summary>

1. Install the dependencies for the modules you use (`./install.sh --print-deps`).
2. Clone this repo to a neutral directory, e.g. `~/src/zabava`.
3. Link or copy it to `${XDG_CONFIG_HOME:-~/.config}/quickshell` with `./install.sh --link` or `--copy`.
4. Make sure `NetworkManager` is running, plus the user services `pipewire`, `pipewire-pulse` and `wireplumber`.
5. Optional: start the clipboard watcher with `wl-paste --watch cliphist store`.
6. Launch it with `qs -c quickshell` or `qs -p ~/.config/quickshell/shell.qml`.

</details>

### Dependencies

| Area | Packages / tools | Used by |
|---|---|---|
| Core | `quickshell`, `niri`, Qt 6 QML/Wayland, coreutils & friends, `curl` | Everything |
| Audio & media | `pipewire`, `wireplumber`, `pipewire-pulse`, `cava`, MPRIS players | Volume, audio, media, Cava |
| Network | `networkmanager` (`nmcli`), `ip` | Network module & popup |
| Clipboard | `wl-clipboard`, `cliphist` | Clipboard menu |
| Theming | `matugen`, `waypaper` (optional) | Color presets, wallpaper theme |
| Fonts | JetBrainsMono Nerd Font, plus an emoji font | Icons everywhere |
| Optional | `upower`, `headsetcontrol`, `playerctl`, `nm-connection-editor`, `polkit` | Fallbacks & system actions |
| Greeter | `greetd`, `niri`, `quickshell`, `systemd`, `polkit` | `greeter/` |

## ⌨️ Keybinds & IPC

Example Niri binds (`~/.config/niri/config.kdl`):

```kdl
binds {
    Mod+A     { spawn "qs" "-c" "quickshell" "ipc" "call" "controlcenter" "toggle"; }
    Mod+Space { spawn "qs" "-c" "quickshell" "ipc" "call" "launcher" "toggle"; }
    Mod+V     { spawn "qs" "-c" "quickshell" "ipc" "call" "clipboard" "toggle"; }
}
```

Every popup can be toggled over IPC with `qs -c quickshell ipc call <target> toggle`:

| Target | Opens |
|---|---|
| `controlcenter` | Control Center |
| `launcher` | App launcher |
| `clipboard` | Clipboard history |
| `powermenu` | Power menu |
| `networkpopup` | Network popup |
| `audiopopup` | Audio popup |
| `playerpopup` | Media player |
| `calendar` | Calendar |
| `weather` | Weather |
| `thememenu` | Theme menu |

## 🔧 Configuration

The repo ships defaults as `*.default.json`. On first run, zabava creates the live files in your XDG directories. Delete a live file to reset that area.

| File | What it controls | Location |
|---|---|---|
| `bar-config.json` | Bar style, presets, module order and visibility | `~/.config/quickshell/` |
| `color-presets.json` | Active color preset, wallpaper light/dark mode | `~/.config/quickshell/` |
| `ui-style.json` | Glass / UI style | `~/.config/quickshell/` |
| `weather.json` | Weather `city` (empty = by IP) and `lang` (default `ru`) | `~/.config/quickshell/` |
| `usage.json` | Launcher frecency history | `~/.local/state/quickshell/` |
| `matugen-colors.json` | Generated Matugen palette | `~/.cache/quickshell/` |

<details>
<summary><b><code>bar-config.json</code> schema</b></summary>

| Field | Type | Description |
|---|---|---|
| `configVersion` | number | Schema version (current: `2`) |
| `style` | string | `islands`, `monolithic` or `full` |
| `activePreset` | string | `my_islands`, `monolithic`, `full` or a user preset |
| `userPresets` | object | User-saved presets |
| `moduleOrder` | object | Module ids per `left` / `center` / `right` |
| `hiddenModules` | array | Module ids hidden from the bar |

Module ids: `workspaces`, `mpris`, `clock`, `volume`, `sysmon`, `layout`, `network`, `tray`, `power`.

</details>

<details>
<summary><b>Weather details</b></summary>

- Requests `https://wttr.in/<city>?M&format=%C|%t|%f|%h|%w|%l&lang=<lang>` with `curl` (metric units, no API key).
- Refreshes every 15 minutes, and when the popup opens with stale data.
- With `city` empty, wttr.in resolves your location from your IP address.

</details>

<details>
<summary><b>Adding a bar module</b></summary>

1. Create a `*Module.qml` component that exposes `implicitWidth` / `implicitHeight` and any popup hooks.
2. Register it in `shell.qml` with a `moduleId` that is compatible with `BarConfig.visibleOrder(...)`.
3. Add its id and metadata to `BarConfig.qml` (`defaultModuleOrder`, `moduleMeta`).
4. Optional: add a Control Center page in `ControlCenter.qml`.
5. Run `qmllint` on the files you touched and test in a live `qs` session.

</details>

## 🔐 Greeter (optional)

The `greeter/` directory has a `greetd` login screen built with the same Quickshell look, launched through Niri.

```bash
./install.sh --greeter            # or: cd greeter && ./deploy.sh --install
cd greeter && ./deploy.sh --uninstall
```

| Installed path | Purpose |
|---|---|
| `/etc/xdg/quickshell/greeter/launch.sh` | Launcher run by greetd |
| `/etc/xdg/quickshell/greeter/shell.qml` | Greeter UI |
| `/etc/polkit-1/rules.d/50-greeter.rules` | Lets the greeter reboot / power off |

> [!WARNING]
> The polkit rule allows the `greeter` user to run `reboot` and `power-off`, **including the `*-multiple-sessions` variants**, without a password. Review it before installing on multi-user systems. `deploy.sh` never enables or disables display managers for you.

## 🩺 Troubleshooting

| Symptom | Fix |
|---|---|
| Squares instead of icons | Install JetBrainsMono Nerd Font and an emoji font, then restart `qs` |
| No audio devices | Check that the `pipewire`, `pipewire-pulse` and `wireplumber` user services are running |
| No network info | Make sure `NetworkManager` is running and `nmcli` is available |
| Empty clipboard history | Run `wl-paste --watch cliphist store` |
| Wallpaper theme not applied | Check `~/.config/waypaper/config.ini` and that `matugen` is installed |

## 🗂 Project layout

```text
zabava/
├── shell.qml                 # entry point: bar, popups, windows
├── *Module.qml               # bar modules
├── *Popup.qml, *Menu.qml     # popups and menus
├── ControlCenter.qml         # settings sidebar
├── *Service.qml, Theme.qml, BarConfig.qml   # singletons and services
├── *.default.json            # default configs
├── greeter/                  # greetd greeter + deploy script
└── install.sh                # installer
```

## 🗑 Uninstall

```bash
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell"
rm -rf "${XDG_STATE_HOME:-$HOME/.local/state}/quickshell" "${XDG_CACHE_HOME:-$HOME/.cache}/quickshell"
```

## 💜 Credits

- [Quickshell](https://quickshell.outfoxxed.me/), the shell framework
- [Niri](https://github.com/YaLTeR/niri), the scrollable-tiling compositor
- [Matugen](https://github.com/InioX/matugen), for palette generation
- [Catppuccin](https://github.com/catppuccin/catppuccin), for the color inspiration

## 📄 License

[MIT](LICENSE) © ukurnnn
