# Launcher and clipboard

Open the launcher with your configured shortcut, or run `qs ipc call launcher toggle`. Type to search, use ↑/↓ to select and Enter to activate. Escape dismisses it.

| Input | What it does |
| --- | --- |
| `editor` | Ranks matching apps, open windows, settings and enabled extension aliases together. An exact window/application match beats a passing mention in a title. Running apps and recent use break close app matches. |
| `#`, `# work` | Switch windows by title, app ID or workspace name/index. Results follow events from the active [Niri or Hyprland backend](COMPOSITORS.md); selection stays on the same window when possible. A closed window cannot be activated. |
| `>`, `> pacman` | Lists built-in actions and enabled extension aliases. Selecting the package action opens its page, not an upgrade. DND changes only when its explicit toggle action is activated. Arbitrary shell text is **not** executed; use a terminal for that. |
| `:`, `: fonts` | Open the Settings page. Settings search does not execute a setting. |
| `= (2 + 3)^2`, `25% of 80`, `2 km to m` | Arithmetic/unit conversion; Enter copies the result. Exponentiation is right-associative (`2^3^2 = 512`) and binds more tightly than a leading minus (`-2^2 = -4`). Input is parsed, not executed. |
| `@ words`, `@ image png` | Search cliphist text or image **metadata**. To include non-concealed entries in general search, select **Include clipboard** under `>`. |
| `? words`, `/ name` | Search the web, or look for local files by name. |

Type `/` to manage allowed directories. Enter `/+ /absolute/path` and press Enter to grant access. Select an existing folder in the list and press Enter to revoke it. General queries of at least three characters include approved files and optional clipboard matches. File searches skip hidden entries and symlinks, with a budget of 16,000 entries or 600 ms per query. Search permissions stay local in `$XDG_CONFIG_HOME/fenestra-launcher.json`.

Page Up and Page Down move five results. Ctrl+Enter or right-click toggles an application's dock pin or copies a file path.

## Clipboard manager

`qs ipc call clipboard toggle` opens history. The search field accepts ↑/↓ and Enter. Pinning protects a specific cliphist record from Fenestra's own cleanup, **not** from eviction by cliphist. Older pins based on preview text are recognized only if exactly one current row matches. Concealed entries cannot be pinned; copying one requires confirmation.

For an image, **Preview** or **Ctrl+P** creates a thumbnail for the selected entry only. Original image data is not kept by Fenestra. This optional feature requires Pillow (Arch package `python-pillow`) and supports recognized raster images up to 8 MiB / 16 megapixels. Viewing metadata and copying still work without Pillow.

**Optional filtered collection.** If you use `wl-paste --watch cliphist store`, replace that watcher in your own startup configuration with the following command; do not run both. Adapt the path if you use a named Quickshell configuration. Fenestra does not start or replace watchers automatically.

```sh
wl-paste --watch python3 "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/tools/clipboard.py" store
```

This wrapper drops events marked sensitive by the source and looks for common password/token/short-code patterns across the entire UTF-8 text, not just its preview. It accepts text up to 1 MiB and recognized raster image formats up to 8 MiB. Detection can miss an unmarked secret or skip ordinary text; it cannot detect secrets pictured in an image. Other clipboard managers and a separately running raw cliphist watcher are unaffected. Previously stored data is not rewritten. In the menu, **Forget concealed…** deletes matching existing entries only after confirmation.

**Retention** is deliberate, not a background purge. Default cleanup keeps 50 unpinned entries plus pins. If you start Quickshell with `FENESTRA_CLIPBOARD_DAYS=7` (range 1–999), Fenestra instead tracks first **observation**, not original copy time. Choose **Older than 7d** and confirm to remove eligible unpinned entries. A reused ID with different visible text starts a new observation. Old ID-only clocks start afresh. With identical truncated previews a database replacement cannot always be distinguished: remove `clipboard-seen.json` from `$XDG_STATE_HOME/quickshell` (default `~/.local/state/quickshell`) before using age cleanup with a replaced database. Concealed entries have no persisted content fingerprint and are excluded from age cleanup; remove them explicitly with **Forget concealed…**. **Clear all** removes even pins and clears observation dates. None of these operations changes the current Wayland selection.
