<p align="center">
  <img src=".github/assets/banner.svg" alt="Fenestra — a glassy Quickshell desktop for Niri" width="100%">
</p>

<p align="center">
  <b>A glassy Wayland desktop shell for <a href="https://github.com/YaLTeR/niri">Niri</a>, built on <a href="https://quickshell.outfoxxed.me/">Quickshell</a>.</b><br>
  Bar, launcher, control center, notifications, dock, desktop widgets, lock screen, Matugen theming, greetd greeter. All in QML.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Quickshell-QML-cba6f7?style=for-the-badge&logo=qt&logoColor=white&labelColor=1e1e2e" alt="Quickshell / QML">
  <img src="https://img.shields.io/badge/compositor-Niri-89b4fa?style=for-the-badge&logo=wayland&logoColor=white&labelColor=1e1e2e" alt="Niri">
  <img src="https://img.shields.io/badge/Arch-ready-f9e2af?style=for-the-badge&logo=archlinux&logoColor=white&labelColor=1e1e2e" alt="Arch Linux">
  <a href="https://github.com/ukurnnn/fenestra/actions/workflows/lint.yml"><img src="https://img.shields.io/github/actions/workflow/status/ukurnnn/fenestra/lint.yml?branch=master&style=for-the-badge&label=lint&labelColor=1e1e2e&color=a6e3a1" alt="Lint"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/ukurnnn/fenestra?style=for-the-badge&labelColor=1e1e2e&color=f5c2e7" alt="MIT License"></a>
</p>

<p align="center">
  <a href="#-screenshots">Screenshots</a> •
  <a href="#-features">Features</a> •
  <a href="#-install">Install</a> •
  <a href="#%EF%B8%8F-keybinds">Keybinds</a> •
  <a href="#-configuration">Configuration</a> •
  <a href="#-troubleshooting">Troubleshooting</a>
</p>

<p align="center"><sub><i>Fenestra</i> is Latin for “window”. Formerly <i>zabava</i>; old settings backups still import.</sub></p>

---

## 📸 Screenshots

![desktop](docs/screenshots/desktop.png)

<table>
<tr>
<td width="60%" valign="top"><img src="docs/screenshots/control-center.png" alt="Control Center — bar settings"></td>
<td width="40%" valign="top"><img src="docs/screenshots/launcher.png" alt="Launcher"></td>
</tr>
</table>

The same bar in three interface styles (`qs ipc call style set <name>` or Control Center → Theme):

| Glass | Classic | Obsidian |
|---|---|---|
| ![glass](docs/screenshots/style-glass.png) | ![classic](docs/screenshots/style-classic.png) | ![obsidian](docs/screenshots/style-obsidian.png) |

## ✨ Features

- **🧩 Bar**: islands, dynamic island, monolithic and full-width styles; configurable modules (workspaces, window, MPRIS, clock, volume, system monitor, updates, layout, network, tray, power)
- **🚀 Launcher**: frecency ranking, keyboard-driven; searches windows, apps, calculator, unit converter, clipboard history
- **🎛 Control Center**: pages for network, audio, display, notifications, bar, dock, widgets, fonts, updates, colors, power; settings search (`Ctrl+F`)
- **🎨 Theming**: [Liquid Glass](docs/CONFIGURATION.md#liquid-glass) (Silk background, refractive media controls, cursor highlights and optional Niri blur), classic, obsidian; Matugen palettes, colors from your wallpaper
- **🔊 Audio & media**: PipeWire devices, headphone battery, MPRIS popup, Cava visualizer, OSD
- **🔔 Notifications**: popups and history grouped by app; manual and scheduled DND
- **🖥 Desktop**: dock on any edge, draggable desktop widgets (clocks, stat rings, graphs), lock screen (`WlSessionLock` + PAM), screenshots and screen recording
- **🌐 System**: Wi-Fi via NetworkManager, Bluetooth, brightness, power profiles, package updates, calendar, weather (wttr.in, no API key), config guard for broken JSON

## 📦 Install

```bash
git clone https://github.com/ukurnnn/fenestra.git ~/src/fenestra
cd ~/src/fenestra
./install.sh --all      # dependencies (pacman + yay/paru) and symlink to ~/.config/quickshell
qs                      # or: qs -p ~/.config/quickshell/shell.qml
```

The shell lives in `shell/`; `--link` and `--copy` take that folder as the Quickshell config. Don't clone directly into `~/.config/quickshell` if you plan to use `--link`.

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

`--link`/`--copy` back up an existing target first. Auto-install targets **Arch Linux**; elsewhere run `--print-deps` and install manually.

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

Missing tools are detected at runtime, and you get one notification listing what to install.

</details>

<details>
<summary><b>Manual setup</b></summary>

1. Install dependencies (`./install.sh --print-deps`).
2. Clone anywhere, then `./install.sh --link` (or `--copy`).
3. Make sure `NetworkManager` and the user `pipewire`, `pipewire-pulse`, `wireplumber` services run.
4. Optional clipboard history: `wl-paste --watch cliphist store`.
5. Launch with `qs`.

</details>

### Recommended Niri blur settings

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

Everything runs over Quickshell IPC (`qs ipc call <target> <function>`). Example Niri `binds`:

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

Most settings live in the Control Center. They are stored as JSON in `~/.config/quickshell/`, with defaults in `*.default.json`. On start, `ConfigGuard` validates them: broken files are backed up as `<name>.bak` and reset.

| File | Controls |
|---|---|
| `bar-config.json` | Bar style, module order & visibility, compact mode |
| `dock-config.json` | Dock on/off, icon size, edge, pinned apps |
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

A Quickshell greeter for `greetd`, launched through Niri:

```bash
./install.sh --greeter              # or: cd greeter && ./deploy.sh --install
cd greeter && ./deploy.sh --uninstall
```

It installs into `/etc/xdg/quickshell/greeter/` plus a polkit rule that lets the `greeter` user reboot and power off (review `*-multiple-sessions` on multi-user systems). It does **not** enable `greetd`; the script prints enable and rollback steps.

## 🩺 Troubleshooting

- **Squares instead of icons**: install JetBrainsMono Nerd Font and an emoji font, then restart Quickshell.
- **No audio devices**: check that PipeWire/WirePlumber user services run.
- **No network info**: check `NetworkManager` and `nmcli`.
- **Empty clipboard history**: run `wl-paste --watch cliphist store`.
- **Screenshots/recording fail**: install `grim` + `slurp`, and `wf-recorder` or `wl-screenrec`.
- **Wallpaper colors not applied**: check `~/.config/waypaper/config.ini` and that `matugen` is installed.
- **Lock screen**: needs a PAM service at `/etc/pam.d/quickshell`. Keep a TTY handy while testing.

## 🗑 Uninstall

```bash
rm -rf ~/.config/quickshell ~/.local/state/quickshell ~/.cache/quickshell
cd ~/src/fenestra/greeter && ./deploy.sh --uninstall   # if the greeter was installed
```

## 🤝 Contributing

Repo layout, how to add a Control Center page or bar module, tested versions: **[docs/CONTRIBUTING.md](docs/CONTRIBUTING.md)**.

Changes: [CHANGELOG.md](CHANGELOG.md) · Security reports: [SECURITY.md](SECURITY.md)

## 💜 Credits

[Quickshell](https://quickshell.outfoxxed.me/) · [Niri](https://github.com/YaLTeR/niri) · [Matugen](https://github.com/InioX/matugen) · [Catppuccin](https://github.com/catppuccin) for the palette inspiration

## 📄 License

[MIT](LICENSE)
