# Dock app list filter — short design (2026-11-25)

## Intent

The dock settings list currently shows the first 8 entries from all `.desktop` files after a `NoDisplay` check. After the pinned Thunar, that produced `About Xfce`, `btop++`, `Bulk Rename`, `CMake`, `Crosshair Overlay`, games, etc. The user asked to filter out system/developer/helper utilities. The chosen approach is the launcher blacklist **plus** dock-specific rules.

## Goals

- Hide helper/system/developer entries from the dock pin list by matching case-insensitive tokens against desktop-entry id and name.
- Keep already pinned apps resolved and visible even when their id/name matches a filter token.
- Leave the user's `dock-config.json` and all other runtime configs byte-identical.

## Non-goals

- No changes to `AppLauncher.qml`, launcher ranking, frecency, `usage.json`, or `usage.default.json`.
- No changes to bar style, niri, dock hover behavior, icon size options, or the `enabled` compatibility field.
- No schema version bump and no rewrite of `dock-config.default.json`.

## Constraints / approaches

1. Launcher blacklist only — rejected: `About Xfce`, `Bulk Rename`, `CMake`, `Crosshair Overlay` still appear.
2. **Launcher blacklist + dock-specific tokens — chosen.** `DockConfig.qml` gets a local token list; no code is copied into the launcher and no shared singleton is introduced.
3. Explicit id blacklist only — rejected: brittle and misses new helper entries.

## Decisions

- Tokens are the existing launcher set (`avahi`, `bssh`, `bvnc`, `qv4l2`, `qvidcap`, `kdeconnect`, `xterm`, `uxterm`, `htop`, `java`, `openjdk`, `jconsole`, `jshell`, `qdbusviewer`, `linguist`, `designer`, `assistant`, `pinentry-qt`) plus dock rules: `about`, `settings`, `bulk-rename`, `cmake`, `crosshair`, `grub-customizer`, `lstopo`, `yad-`, `legacy-launcher`, `proxy`, `handler`, `zeroconf`, `locality`.
- Matching is a case-insensitive substring check on both `entry.id` and `entry.name`.
- `refreshApps()` keeps two collections: all non-`NoDisplay` entries for resolving existing pins, and the filtered subset for the selectable list. `resolvedPins` is appended first, then the filtered remainder sorted by name, preserving the current ordering contract.
- `availableApps` is capped to 8 rows in `CCDockPage.qml` as before; with the live Thunar pin the first rows become `btop++`, `Code - OSS`, `Dota 2`, `Files`, `Firefox`, `Flameshot`, etc.
- Verification: RED→GREEN structural/JS checks in `/tmp/opencode/dock-filter-assert.*`, full-tree `qmllint`, isolated `qs` smoke, then local fast-forward delivery with no push.
