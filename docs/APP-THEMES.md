# Matugen application themes

Settings → **Colors → App themes** detects supported targets on request, previews only the files that would change, and lets you opt in to follow committed Fenestra palette changes. There is no system-wide app/theme scanner, no package installation, no per-app timer, no browser profile inspection and no automatic restarts. A generated theme is not confirmation that a running application has reloaded it.

## Supported adapters

The page distinguishes discovered applications from leftover configuration directories. Choose **Apply once** for a single export or **Enable sync** to follow palette changes. Before the first include, Fenestra saves the original Kitty or GTK file in `$XDG_CONFIG_HOME/fenestra/theme-sync/backups/<adapter>/<digest>.bak`. These private copies survive rollback. Identical originals share a copy.

| Target | Managed location under `$XDG_CONFIG_HOME` | Activation |
| --- | --- | --- |
| Kitty | `kitty/fenestra-colors.conf`, marked include in `kitty/kitty.conf` | Reload Kitty's config or reopen the terminal; colors only, not opacity/font/other settings. |
| GTK 3 / GTK 4 | `gtk-3.0/fenestra-colors.css`, `gtk-4.0/fenestra-colors.css`, marked import in their respective `gtk.css` | Reopen app. Named colors only; themes with hard-coded colors or individual GTK CSS rules, including some libadwaita applications, may override these. Not a complete GTK theme. |
| Neovim | `nvim/colors/fenestra.lua` | `:colorscheme fenestra`, optionally add `vim.cmd.colorscheme('fenestra')` to your own configuration. Reload the scheme after changes. |
| Alacritty | `alacritty/fenestra.toml` | Add the displayed path to `general.import` in your own TOML configuration. Remove that entry if you disable the export. |
| Chromium / Chrome / Brave | `fenestra/theme-sync/chromium/manifest.json` | Open `chrome://extensions`, enable Developer mode, choose Load unpacked and select the manifest's directory. Reload the theme after colors change. Browser or managed-policy differences may prevent unpacked themes. |
| Firefox | `fenestra/theme-sync/firefox/manifest.json` | Open `about:debugging#/runtime/this-firefox`, choose Load Temporary Add-on and select `manifest.json`. Reload after palette changes; temporary addon is removed at browser restart. No unsigned permanent installation or profile tweaks. |

Browsers receive native theme manifests (browser chrome and supported new-tab colors), not injected website CSS. The browser decides what theme properties it honors. Browser/Neovim adapters update the exported files but do not modify an application's configuration to activate or reload them. Rollback removes the export; select a previous browser theme or Neovim colorscheme manually if needed. No web pages, browser data, or extensions with permissions are touched.

## CLI

Run from the installed shell directory (usually `~/.config/quickshell`):

```sh
python3 tools/app-theme-sync.py list
python3 tools/app-theme-sync.py preview kitty --auto
python3 tools/app-theme-sync.py apply kitty --auto
python3 tools/app-theme-sync.py apply firefox       # one export, no ongoing sync
python3 tools/app-theme-sync.py auto                # only targets explicitly opted in
python3 tools/app-theme-sync.py rollback kitty
```

The palette is the actual committed `quickshell/matugen-colors.json`, not the live preview from Theme Studio. `--palette PATH` accepts another flat Fenestra palette for manual commands. `preview` makes no writes and reports the paths and palette. `apply --expect DIGEST` rejects a palette that changed since preview (Settings does this automatically). `apply` without `--auto` writes once; with `--auto`, Fenestra's existing palette-change watcher refreshes the generated files only when needed. It does not poll applications or parse arbitrary user configuration formats.

The state is `fenestra/theme-sync/state.json` under `$XDG_CONFIG_HOME` (defaults to `~/.config`). Only generated files with recorded content digests are changed or removed; files with no Fenestra ownership, symlinks, hardlinks, unsupported encodings and edited managed files/includes cause a conflict rather than an overwrite. Kitty and GTK imports are added as precisely marked blocks. Rollback removes the exact block and generated files, preserving changes outside the marker. In a conflict, review and restore the last generated file/marker or remove it manually; there is deliberately no force flag. A crash during a multi-file operation may leave an unowned generated file; it is also refused rather than silently replaced. Browser theme export does not require opening the browser.

Theme adapters are fixed, allowlisted renderers accepting hex colors only. To add an adapter, define its target and generated path(s), renderer and activation instructions, extend tests with an isolated home, and keep it opt-in. The app manager does not promise universal theming for arbitrary apps or custom browser extensions.

Browser manifest reference: [Chrome themes](https://developer.chrome.com/docs/extensions/develop/ui/themes), [Firefox theme manifest](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/manifest.json/theme), [Firefox temporary extension loading](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Your_first_WebExtension).
