# Fenestra Next

This testing branch continues the [design audit](DESIGN-AUDIT.md). It retains
Glass, Material UI and Classic. It does not replace Niri or change wallpaper
configuration.

## What's included

- **Settings search:** type `:` in the launcher to list settings. Enter opens
  the matching page without executing a system action.
- **Theme Studio:** use `: theme studio` to preview a style, a built-in palette,
  font or UI scale. Nothing is written during preview. Apply saves; Cancel,
  Esc and leaving the page discard the draft.
- **Layout Studio:** use `: layout studio` to inspect the selected output and
  adjust the bar, dock and built-in widget placement. Direct controls apply
  immediately; use the detailed editors for additional settings.
- **Widget placement:** open Widgets or Layout Studio and choose Arrange.
  Drag the desktop clock and resource widget; return to the editor and choose
  Done to leave edit mode. Grid visibility and snapping are independent, with
  a 16, 24, 32, 48 or 64 logical-pixel step. The grid appears only while editing,
  and changing grid preferences does not rearrange existing widgets. Manually
  placed widgets can use the full output, including the space occupied by the
  bar and dock; automatic corner presets retain their panel-aware spacing. Extension cards
  are passive and use their configured shelves, not the draggable grid.
- **Dynamic Island:** shows recording, pending updates and Do Not Disturb
  where applicable, alongside the existing media controls.
- **Workspace Overview:** use `qs ipc call workspaceoverview toggle` to browse
  workspaces and windows. It uses icons instead of captured window contents.

## Update an existing checkout

From the checkout that your installer links to (for example `~/fenestra`):

```sh
cd ~/fenestra
git status --short
git fetch origin refs/heads/codex/fenestra-next:refs/remotes/origin/codex/fenestra-next
git switch codex/fenestra-next
git pull --ff-only origin codex/fenestra-next
```

Check any local changes before switching; do not use a force switch. Restart
Quickshell the same way you normally launch it. If you installed with `--link`,
the symlink already points to the updated checkout. If you installed with
`--copy`, export your settings first and rerun `./install.sh --copy`. The
installer offers to back up the existing config directory; keep that backup,
then restore your settings with the built-in import if needed.

A Niri rebuild is not required. The optional [compositor-level refraction
setup](CONFIGURATION.md#optional-control-center-refraction) remains separate.
See [render validation](RENDER-VALIDATION.md) for the repeatable 100%/150%
checks and the limits of the measurements.

To return to the stable source branch, switch back to `master` and restart
Quickshell (or reapply the copy install). This does not undo settings you
explicitly saved while trying Next; use your settings backup for that.
