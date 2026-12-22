# Fenestra Extensions · API v1

Extensions in this release are **data, not programs**. A local JSON manifest can add searchable launcher shortcuts to existing Control Center pages. A shortcut opens the page only when the user selects it; it cannot change the setting. No marketplace, download or background extension polling is involved.

## Try it

1. Open **Control Center → Extensions** (or search for `: extensions` in the launcher).
2. The bundled **Studio shortcuts** example is off by default. Review its two destinations and choose **Allow these shortcuts**.
3. Open the launcher, type **Palette desk** or **Layout desk** and select the result. It opens Theme Studio or Layout Studio, respectively.
4. Choose **Shortcuts enabled · Disable** on the same extension to remove both results immediately. One extension's permission never applies to another.

## Add a manifest

From a Fenestra checkout, install the example user manifest (not the bundled one):

```sh
dir="${XDG_CONFIG_HOME:-$HOME/.config}/fenestra/extensions"
mkdir -p -- "$dir"
cp -i -- docs/examples/study.desk.json "$dir/study.desk.json"
```

Choose **Rescan manifests**. New entries start off; the manager shows the requested permission and each title → destination before enabling. The launcher also refreshes on opening if its last scan is more than five seconds old. Remove the JSON file and rescan to remove the entry. Manifests belong **outside** the Quickshell QML directory. Back up or sync them separately if desired; settings/profile imports do not silently grant permissions.

```json
{
  "apiVersion": 1,
  "id": "study.desk",
  "name": "Reading desk",
  "description": "A shorter route to font settings.",
  "capabilities": ["launcher.alias"],
  "aliases": [
    {
      "id": "type",
      "title": "Reading type",
      "page": "fonts",
      "keywords": ["reading", "шрифт"]
    }
  ]
}
```

### Contract

- A manifest is a regular UTF-8 `<id>.json` file, at most **16 KiB**. ID is one to three dot-separated segments, each matching `[a-z][a-z0-9-]{0,20}`. `fenestra.*` is reserved for bundled manifests. Subdirectories are not searched. No symlinks, duplicate JSON keys, unknown fields or silently ignored capabilities.
- `apiVersion` must be the integer `1`. Required fields: `id`, `name` (1–64 characters), `capabilities` (exactly `["launcher.alias"]`) and `aliases` (1–8 entries). `description` is optional (1–180 characters).
- Each alias requires a unique-in-manifest `id` matching `[a-z][a-z0-9-]{0,23}`, a `title` (1–64 characters) and a `page`. Optional `keywords`: up to six strings, each 1–32 characters. Labels are printable plain text; markup brackets, control characters, empty strings and leading/trailing whitespace are rejected.
- Allowed page IDs: `audio`, `bar`, `bluetooth`, `colors`, `display`, `dock`, `fonts`, `general`, `layoutstudio`, `network`, `notifications`, `power`, `studio`, `widgets`. A destination such as `power` only opens its settings; an alias cannot reboot the computer. URLs, commands, file paths and arbitrary IPC routes are not destinations.
- Each folder supports up to 32 manifests and 128 total directory entries. An over-limit folder is skipped with a warning instead of enabling a nondeterministic subset. An individually malformed manifest is listed as **Skipped**; valid neighbors remain independent.
- Titles are display labels, not executable expressions. Shortcut identity is `<extension-id>/<alias-id>`, independent of the display name. Launch-time resolution uses the current approved catalog; a removed/disabled ID no longer navigates after refresh.

### Permissions and recovery

Exact approved file bytes are fingerprinted. Editing an active manifest, even just the formatting, disables the new definition on the next scan. Review its destinations again before granting it. Reverting to exactly the previously approved bytes restores that grant unless revoked. Permission files are private, independent and atomically replaced under `${XDG_STATE_HOME:-$HOME/.local/state}/fenestra/extension-grants-v1/`. Reading the catalog alone does not write state.

If the worker fails, the shell drops its catalog and keeps running. Fix or remove the affected JSON and rescan. To diagnose a broken setup, stop Fenestra normally and launch it with **`FENESTRA_NO_EXTENSIONS=1`** in its environment: the manager and launcher will not start the broker or read any manifest. Restart without the flag to restore normal operation.

To explicitly revoke a single permission even after its manifest was removed, from the checkout run:

```sh
python3 -I -B -S shell/tools/extensions.py disable study.desk
```

The helper prints its new catalog as JSON; rescan the running shell. In a copied Quickshell install the script is in `tools/extensions.py` under that configuration's root.

### Where isolation ends

A trusted, short-lived Python process validates bounded files and emits versioned JSON. A five-second watchdog protects the shell from a stalled helper. Fenestra never imports an extension's QML/JavaScript, starts a program chosen by a manifest, or fetches URLs for it. No third-party code runs in the broker either. This data-only boundary is **not** a general-purpose OS sandbox or protection against another process that already controls your user account or modifies Fenestra itself. Keep manually-installed untrusted code out of the Quickshell configuration.

Third-party scripted widgets, native binaries and custom drawing are **not supported**. A future executable extension API would require a separately sandboxed renderer, explicit resource/IPC brokerage, per-process isolation and revocation tests before it can load any such module.
