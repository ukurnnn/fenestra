<p align="center">
  <img src=".github/assets/banner.svg" alt="Fenestra — a glassy Quickshell desktop for Niri" width="100%">
</p>

<p align="center">
  <b>A complete Wayland desktop shell built on <a href="https://quickshell.outfoxxed.me/">Quickshell</a>, made for <a href="https://github.com/YaLTeR/niri">Niri</a>.</b><br>
  Bar, launcher, control center, notifications, dock, desktop widgets, lock screen, Matugen theming and an optional greetd greeter — all in QML.
</p>

<p align="center"><sub><i>Fenestra</i> is Latin for “window”: a shell for Niri's windows, made of glass. Formerly called <i>zabava</i>; settings backups from that name still import.</sub></p>

<p align="center">
  <img src="https://img.shields.io/badge/Quickshell-QML-cba6f7?style=for-the-badge&logo=qt&logoColor=white&labelColor=1e1e2e" alt="Quickshell / QML">
  <img src="https://img.shields.io/badge/compositor-Niri-89b4fa?style=for-the-badge&logo=wayland&logoColor=white&labelColor=1e1e2e" alt="Niri">
  <img src="https://img.shields.io/badge/Arch-ready-f9e2af?style=for-the-badge&logo=archlinux&logoColor=white&labelColor=1e1e2e" alt="Arch Linux">
  <a href="https://github.com/ukurnnn/zabava/actions/workflows/lint.yml"><img src="https://img.shields.io/github/actions/workflow/status/ukurnnn/zabava/lint.yml?branch=master&style=for-the-badge&label=lint&labelColor=1e1e2e&color=a6e3a1" alt="Lint"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/ukurnnn/zabava?style=for-the-badge&labelColor=1e1e2e&color=f5c2e7" alt="MIT License"></a>
  <a href="https://github.com/ukurnnn/zabava/stargazers"><img src="https://img.shields.io/github/stars/ukurnnn/zabava?style=for-the-badge&labelColor=1e1e2e&color=fab387" alt="Stars"></a>
</p>

<p align="center">
  <a href="#-screenshots">Screenshots</a> •
  <a href="#-features">Features</a> •
  <a href="#-install">Install</a> •
  <a href="#%EF%B8%8F-keybinds">Keybinds</a> •
  <a href="#-configuration">Configuration</a> •
  <a href="#-greeter-optional">Greeter</a> •
  <a href="#-troubleshooting">Troubleshooting</a>
</p>

---

## 📸 Screenshots

The same bar in the three interface styles — switch with `qs ipc call style set <name>` or Control Center → Theme:

| Glass (`glass`) | Classic (`classic`) | Obsidian (`obsidian`) |
|---|---|---|
| ![glass](docs/screenshots/style-glass.png) | ![classic](docs/screenshots/style-classic.png) | ![obsidian](docs/screenshots/style-obsidian.png) |

### Desktop

![desktop](docs/screenshots/desktop.png)

### Control Center & launcher

<table>
<tr>
<td width="60%" valign="top"><img src="docs/screenshots/control-center.png" alt="Control Center — bar settings"></td>
<td width="40%" valign="top"><img src="docs/screenshots/launcher.png" alt="Launcher"></td>
</tr>
</table>

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

**🧩 Bar**
- Four styles: **islands**, **dynamic island** (grows symmetrically with its content), **monolithic** and **full-width**, with animated transitions
- Configurable module order & visibility, compact ring-gauge mode
- Workspaces, window, MPRIS, clock, volume, system monitor, **updates**, layout, network, tray, power

**🚀 Launcher**
- Frecency ranking, fully keyboard-driven
- Searches Niri windows, apps, a calculator (percentages & functions), an offline unit converter and clipboard history

**🎛 Control Center**
- Sidebar with pages for network, audio, display, notifications, bar, dock, widgets, fonts, updates, colors, power and general settings
- **Settings search** (`Ctrl+F`) that jumps straight to the right page
- Lazy-loaded pages for instant opening
- **UI font & global font scale** (presets + slider)

**🎨 Theming**
- Three interface styles: liquid **glass** (SDF bevel shader over Niri's blur), **classic** and **obsidian**
- Matugen palettes, automatic colors from your wallpaper (`waypaper`), custom presets

</td>
<td width="50%" valign="top">

**🔊 Audio & media**
- PipeWire output/input and device switching
- Best-effort headphone battery
- MPRIS player popup and Cava visualizer, OSD

**🔔 Notifications**
- Popups and history grouped by app
- Manual & scheduled DND (cross-midnight), urgent passthrough

**🖥 Desktop**
- Dock with pinned apps (any screen edge)
- Draggable, resizable desktop widgets: digital/analog clocks, stat rings or live graphs
- Lock screen (`WlSessionLock` + PAM, multi-monitor)
- Screenshots & screen recording with a `REC` indicator

**🌐 System**
- Wi-Fi via NetworkManager, Bluetooth, brightness, power profiles
- Pending package updates (`checkupdates` / `pacman -Qu`) on the bar
- Calendar and weather (wttr.in, no API key)
- Config guard: broken JSON is backed up and reset to safe defaults

</td>
</tr>
</table>

## 📦 Install

### Quick (Arch Linux)

```bash
git clone https://github.com/ukurnnn/zabava.git ~/src/zabava
cd ~/src/zabava
./install.sh --all
```

`--all` installs dependencies (`pacman` + `yay`/`paru` for AUR) and symlinks the repo to `~/.config/quickshell`. Don't clone directly into `~/.config/quickshell` if you plan to use `--link`.

Then start the shell:

```bash
qs
# or
qs -p ~/.config/quickshell/shell.qml
```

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
```

`--link`/`--copy` refuse to run when source and target are the same, and back up an existing target first. Auto-install targets **Arch Linux**; on other distros run `--print-deps` and install the equivalents manually.

</details>

<details>
<summary><b>Dependencies</b></summary>

```bash
sudo pacman -S niri quickshell-git grim slurp wl-clipboard cliphist \
  networkmanager cava brightnessctl ddcutil lm_sensors power-profiles-daemon \
  pipewire pipewire-pulse wireplumber matugen ttf-jetbrains-mono-nerd \
  jq python curl xdg-utils pacman-contrib
# optional
yay -S wf-recorder headsetcontrol waypaper
```

| Area | Packages / tools |
|---|---|
| Core | `quickshell`, `niri`, Qt6 QML/Wayland modules, coreutils, `curl` |
| Audio & media | `pipewire`, `wireplumber` / `pipewire-pulse`, `cava`, MPRIS players |
| Network | `networkmanager` (`nmcli`) |
| Clipboard | `wl-clipboard`, `cliphist` |
| Screenshots & recording | `grim`, `slurp`; optional `wf-recorder` or `wl-screenrec` |
| Theming | `matugen`, optional `waypaper` |
| Updates | `pacman-contrib` (`checkupdates`), falls back to `pacman -Qu` |
| Fonts | JetBrainsMono Nerd Font (+ an emoji font) |
| Greeter | `greetd`, `niri`, `quickshell`, `polkit` |

Missing tools are detected at runtime — you get a single notification listing what to install.

</details>

<details>
<summary><b>Manual setup</b></summary>

1. Install dependencies for the modules you use (`./install.sh --print-deps`).
2. Clone the repo somewhere neutral, then `./install.sh --link` (or `--copy`).
3. Make sure `NetworkManager` and the user `pipewire`, `pipewire-pulse`, `wireplumber` services are running.
4. Optional clipboard history: `wl-paste --watch cliphist store`.
5. Launch with `qs` (it picks up `~/.config/quickshell/shell.qml`).

</details>

### Recommended Niri blur settings

For the `glass` style, keep the layer-rule saturation neutral (values above `1.0` tint the wallpaper):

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

Everything is driven over Quickshell IPC (`qs ipc call <target> <function>`). An example Niri `binds` block:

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

Most things are configured from the Control Center. Settings live as JSON in `~/.config/quickshell/`, with defaults shipped as `*.default.json` in the repo. On every start `ConfigGuard` validates them: broken files are backed up as `<name>.bak` and reset to safe defaults.

| File | What it controls |
|---|---|
| `bar-config.json` | Bar style, module order & visibility, compact mode |
| `dock-config.json` | Dock on/off, icon size, edge, pinned apps |
| `widget-config.json` | Desktop widget styles, positions, scale |
| `font-config.json` | UI font family and global scale |
| `ui-style.json` | Interface style and glass tuning |
| `color-presets.json` | Active color preset, wallpaper light/dark mode |
| `weather.json` | City and language |
| `screenshot-config.json` | Screenshot/recording folders, notifications |

To reset an area, delete its file and restart Quickshell.

📖 Full field reference: **[docs/CONFIGURATION.md](docs/CONFIGURATION.md)**

## 🔐 Greeter (optional)

A Quickshell greeter for `greetd`, launched through Niri:

```bash
./install.sh --greeter              # or: cd greeter && ./deploy.sh --install
cd greeter && ./deploy.sh --uninstall
```

It installs `launch.sh` and `shell.qml` into `/etc/xdg/quickshell/greeter/` and a polkit rule that lets the `greeter` user reboot and power off (including `*-multiple-sessions` — review it on multi-user systems). It does **not** enable `greetd` for you; the script prints enable/rollback instructions.

## 🩺 Troubleshooting

- **Squares instead of icons** — install a Nerd Font (JetBrainsMono Nerd Font) and an emoji font, then restart Quickshell.
- **No audio devices** — check that PipeWire/WirePlumber user services are running.
- **No network info** — check that `NetworkManager` is running and `nmcli` is available.
- **Empty clipboard history** — run `wl-paste --watch cliphist store`.
- **Screenshots/recording fail** — install `grim` + `slurp`, and `wf-recorder` or `wl-screenrec`.
- **Wallpaper colors not applied** — check `~/.config/waypaper/config.ini` and that `matugen` is installed.
- **Lock screen** — needs a PAM service at `/etc/pam.d/quickshell`; keep a TTY handy while testing.

## 🗑 Uninstall

```bash
rm -rf ~/.config/quickshell                       # symlink or copy
rm -rf ~/.local/state/quickshell ~/.cache/quickshell
cd ~/src/zabava/greeter && ./deploy.sh --uninstall  # if the greeter was installed
```

## 🤝 Contributing

Repo layout, how to add a Control Center page or a bar module, and tested versions: **[docs/CONTRIBUTING.md](docs/CONTRIBUTING.md)**.

## 💜 Credits

[Quickshell](https://quickshell.outfoxxed.me/) · [Niri](https://github.com/YaLTeR/niri) · [Matugen](https://github.com/InioX/matugen) · [Catppuccin](https://github.com/catppuccin) for the palette inspiration

## 📄 License

[MIT](LICENSE)
