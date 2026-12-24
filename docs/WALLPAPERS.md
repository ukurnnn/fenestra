# Wallpaper picker

← [Back to README](../README.md)

Fenestra includes a local animated wallpaper gallery. It is an optional UI for an existing Wayland wallpaper daemon, not a daemon itself. The installer and updates do not set an image, install a wallpaper backend, start a daemon or change your compositor shortcuts.

## Open and use

From the running Fenestra session:

```bash
qs ipc call wallpaper toggle
```

You can also open the launcher and choose `> wallpaper` (or `> обои`). Typing the action only lists it; choose the result to open the gallery.

For a custom shell location, use the same path as at startup:

```bash
qs -p /path/to/shell.qml ipc call wallpaper toggle
```

The gallery initially looks for `Wallpapers` inside the XDG Pictures directory (normally `~/Pictures/Wallpapers`). If the default is absent, the saved Waypaper folder is a fallback. Choose another local folder using the picker’s folder control; the choice and favorites persist in `${XDG_CONFIG_HOME:-$HOME/.config}/fenestra/wallpaper-picker.json`, separately from Quickshell's installed source. Applying a wallpaper does not move, rename or delete your image. Ordinary Fenestra updates leave this separate preferences file alone.

- Search by name and filter by favorites. Select a thumbnail for a larger preview; the current wallpaper is identified using the daemon's state.
- The color preview is generated from the selected image through Matugen, where available. It is not a request to change the saved shell or application palette.
- Select an available transition (fade, grow, wave, or no transition) and use **Apply** to set the image on the output the picker was opened for. Browsing, refreshing, selecting, changing filters and closing the panel do not set a wallpaper.
- Use **Ctrl+F** to search and the arrow keys to navigate images. **Ctrl+D** toggles the selected favorite, **Enter** applies the selection and **Esc** dismisses the picker. Use the shell's animation preference for reduced UI motion, and select no wallpaper transition if you also want an immediate daemon image change.

The current **Color mode** determines whether the preview is dark or light. If the shell is already using **Automatic colors**, the existing wallpaper watcher queries the displayed image for its selected output and follows it through Matugen. Other saved color schemes are not switched to Automatic colors just because a wallpaper was applied. The separate [app-theme synchronization](APP-THEMES.md) follows committed palettes for targets you have explicitly enabled; a wallpaper preview alone cannot change app colors.

## Requirements and troubleshooting

- Use a running **awww** or **swww** daemon in the same Wayland session to apply images. `./install.sh --check` reports whether a client command is on PATH, not whether the daemon is active. The gallery does not launch a daemon for you or rely on Waypaper or Matuwall to apply images.
- `matugen` is optional for previewing and automatically deriving the shell palette; not having it should not prevent image browsing. Reopen or refresh the gallery after addressing a missing dependency. Keep the existing wallpaper setup if you do not use either supported daemon.
- If the picker is unavailable, inspect `qs ipc show`, and verify that the running Fenestra configuration matches the one selected by your shortcut. Do not copy compositor socket paths or instance IDs between sessions.
- If the collection is empty, choose the actual local image directory. If no live wallpaper backend is available, the preview does not imply the image can be applied.

## Optional Super+W migration

First open the gallery from a terminal, verify your collection and close it with Esc. Back up the compositor configuration or save your original shortcut line before changing anything. Use **one** binding only: replace an existing Super+W wallpaper action (including Matuwall), rather than adding a second competing binding. The installer does not perform this migration.

**Niri** — merge this binding into your existing `binds` block; `Mod` normally corresponds to Super on a desktop session:

```kdl
Mod+W { spawn "qs" "ipc" "call" "wallpaper" "toggle"; }
```

If your original config explicitly used `Super+W`, use the same modifier instead. Preserve any `-p` argument if you use a custom Fenestra path. Validate your edited Niri configuration before relying on the shortcut.

**Hyprland** (Lua config):

```lua
hl.bind("SUPER + W", hl.dsp.exec_cmd("qs ipc call wallpaper toggle"))
```

This line is commented out in the [optional integration example](../integrations/hyprland/fenestra.lua). Use the equivalent `exec` binding in older Hyprland configuration formats, rather than pasting Lua into an incompatible config. For example, on a traditional Hyprland config:

```ini
bind = SUPER, W, exec, qs ipc call wallpaper toggle
```

**Undo:** restore the original binding line from your saved copy, or remove the new line if there was no previous binding. Reload the compositor configuration normally. Your original wallpaper manager was not removed; rolling back the shortcut does not modify any images or other Fenestra settings. To undo an applied image, choose your previous wallpaper through your preferred wallpaper manager.
