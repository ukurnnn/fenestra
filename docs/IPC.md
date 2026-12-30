# IPC reference

← [Back to README](../README.md)

Quickshell IPC targets are registered with `IpcHandler`. Inspect available targets and signatures at runtime:

```bash
qs ipc show
```

For the default configuration (`~/.config/quickshell/shell.qml`) call functions directly with `qs ipc call`. If the shell was started from another path/config, pass the same `-p` before `ipc`:

```bash
qs ipc call <target> <function> [args...]
qs -p /path/to/quickshell ipc call <target> <function> [args...]
```

The launcher, Settings and Workspace Overview share exclusive keyboard focus. Opening one closes the others. To check a shortcut, run `qs ipc call launcher isOpen` or `qs ipc call controlcenter isOpen` before and after toggling. Both commands return `true` or `false`. If a target is missing, use `qs list` to check that the running configuration is the main `shell/shell.qml` and that the shortcut selects the same instance.

| Target | Functions | Examples |
|---|---|---|
| `controlcenter` | `toggle()`, `isOpen()`, `current()` (selected page id), `open(page)`, `search(query)` where page is a Settings page ID (`network`, `bluetooth`, `audio`, `display`, `notifications`, `bar`, `dock`, `widgets`, `fonts`, `studio`, `updates`, `colors`, `power`, `general`) | `qs ipc call controlcenter toggle`<br>`qs ipc call controlcenter open notifications`<br>`qs ipc call controlcenter search шрифт` |
| `launcher` | `toggle()`, `isOpen()` | `qs ipc call launcher toggle` |
| `workspaceoverview` | `toggle()`, `isOpen()` | `qs ipc call workspaceoverview toggle` |
| `notifications` | `open()` (opens Settings on the Notifications page), `clear()`, `count()` | `qs ipc call notifications open`<br>`qs ipc call notifications clear` |
| `dnd` | `toggle()`, `enable()`, `disable()`, `set(on\|off\|toggle)`, `status()` | `qs ipc call dnd toggle`<br>`qs ipc call dnd status` |
| `style` | `set(glass\|classic\|material)`, `cycle()`, `current()` (committed style), `effective()` (displayed style, including a Theme Studio preview) | `qs ipc call style set classic`<br>`qs ipc call style cycle` |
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
| `wallpaper` | `toggle()`, `open()`, `close()`, `isOpen()` | `qs ipc call wallpaper toggle`<br>`qs ipc call wallpaper isOpen` |
| `widgetedit` | `toggle()`, `setEnabled(bool)`, `reset()` | `qs ipc call widgetedit toggle` |

Functions that return a value (for example `style current`, `dnd status`, `notifications count`) print the result to stdout.

## Search settings from the launcher

Open the launcher (for example with `qs ipc call launcher toggle`), then type
`:` to list settings pages, or narrow it down with `: fonts`, `: dnd`, or
`: шрифт`. Use ↑/↓ and Enter or click a result to open the corresponding
Settings page. Its language follows the shell, and search reuses the
settings panel’s aliases. Results only navigate: they do not change a setting,
start an update, or perform a power action. The existing `=`, `>`, `?`, and
`/` modes are unchanged.

## Layout Studio

Open Settings → Layout Studio, use `qs ipc call controlcenter open layoutstudio`,
or search for `: layout studio` in the launcher. The desktop diagram follows the
rendered bar modules, the revealed dock and normalized widget positions. Scrolling
an overflowing bar also moves the corresponding modules on the map. Toggle the dock,
clock or monitor, or select a bar module to move it, reorder it or change its visibility.
These controls use the same settings as the original editors and apply immediately.
Drag a widget or its corner on the map. The guides and distances use logical pixels.
Escape cancels an active drag. Drag a bar or dock marker toward any edge to move it.
Undo with Ctrl+Z and redo with Ctrl+Shift+Z or Ctrl+Y. **Reset item** returns the selected
widget to its default corner and scale or restores a panel's default edge.
For pinning apps, changing the bar style or editing on the desktop, open the detailed
Bar, Dock or Widgets editor from the same page.

On a [multi-monitor desktop](MONITOR-PLACEMENT.md), the keyboard command uses
the display selected for shortcuts or follows focus. A click in the shell
uses the invoking display. Select a different display on the map to edit
it while leaving Settings open on the original screen.

## Workspace overview

Run `qs ipc call workspaceoverview toggle` to open an icon-and-title view of
the active compositor's workspaces and windows. It reads compositor events,
not window pixels. Select a workspace to filter the
window list and search app IDs or titles. Use ↑/↓ then Enter, double-click,
or select a row and choose **Focus window** to focus it.
Ctrl+Tab cycles workspace filters. To move a window, select it, choose
**Move…** (or Ctrl+M), then pick a destination and explicitly confirm with
**Move** or Enter. Esc cancels the destination picker before it closes the
overview. Move targets are backend workspace IDs rather than displayed, monitor-relative
indices; a move does not focus the destination. If there is no supported backend,
window management is unavailable.

## Wallpaper picker

Run `qs ipc call wallpaper open` or `qs ipc call wallpaper toggle` to browse
local images. Opening, selection and palette preview do not set a wallpaper.
Only an explicit **Apply** action changes the selected output. See the
[wallpaper picker guide](WALLPAPERS.md) for requirements, controls and optional
Super+W migration.

## Compositor keybinds

For Hyprland, see the [Lua example](../integrations/hyprland/fenestra.lua).
The commands above are identical on both backends; only the binding syntax differs.

### Niri example

Replace `qs` with an absolute path if needed. If the shell is not the default Quickshell configuration, pass `-p /path/to/quickshell` before `ipc` in every binding.

```kdl
binds {
    Mod+A { spawn "qs" "ipc" "call" "controlcenter" "toggle"; }
    Mod+Shift+A { spawn "qs" "ipc" "call" "controlcenter" "open" "general"; }
    Mod+Space { spawn "qs" "ipc" "call" "launcher" "toggle"; }
    Mod+Tab { spawn "qs" "ipc" "call" "workspaceoverview" "toggle"; }
    Mod+V { spawn "qs" "ipc" "call" "clipboard" "toggle"; }
    Mod+Shift+N { spawn "qs" "ipc" "call" "notifications" "open"; }
    Mod+Shift+D { spawn "qs" "ipc" "call" "dnd" "toggle"; }
    Mod+Shift+S { spawn "qs" "ipc" "call" "style" "cycle"; }
    // Opt in after testing; replace any existing Mod+W binding, do not add a duplicate.
    // Mod+W { spawn "qs" "ipc" "call" "wallpaper" "toggle"; }
    Mod+Alt+L { spawn "qs" "ipc" "call" "lock" "lock"; }
    Mod+Shift+L { spawn "qs" "ipc" "call" "lock" "lock"; }
    Mod+Alt+C { spawn "qs" "ipc" "call" "calendar" "toggle"; }
    Print { spawn "qs" "ipc" "call" "screenshot" "captureArea"; }
    Mod+Print { spawn "qs" "ipc" "call" "screenshot" "captureScreen"; }
    Mod+Shift+Print { spawn "qs" "ipc" "call" "screenshot" "captureWindow"; }
    Mod+Alt+R { spawn "qs" "ipc" "call" "screenshot" "recordToggle"; }
}
```
