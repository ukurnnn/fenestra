# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- `shell/tools/profile.py`: save, apply and list named settings profiles (`save`, `apply`, `list`).
- `shell/tools/first-run.py`: terminal setup for style, bar layout and dock. Refuses to overwrite existing settings without `--force`.
- `shell/tools/niri-binds.py`: prints a Niri `binds` block for the IPC keybinds, with a choice of modifier.
- Tests for profiles, first-run and niri-binds; a test that checks the bar module list against `BarConfig.qml`.

### Changed
- Glass now uses the preview’s Silk background and refraction on panels and the bar. Turn off **Фон Silk** in Glass settings to keep your desktop wallpaper visible.
- The player popup and `qs -p shell/liquid-glass/preview.qml` share the same playback capsule. The heart pins the selected player in the popup.

### Fixed
- Importing a settings backup (or applying a profile) dropped the **Updates** module from the bar.
- Imported `ui-style.json` and `bar-config.json` were written with old schema versions (4 and 3), so the shell re-migrated them on every import. They now carry the current versions (6 and 4).

## [0.1.0] - 2026-12-18

### Changed
- Renamed the project from **zabava** to **Fenestra**: banner, README, Control Center strings.
- Settings backups export as `fenestra-backup-*.json` with `"app": "fenestra"`. Backups made under the old name still import.
- All shell sources moved into `shell/` (the Quickshell config). The repo root keeps the installer, greeter, docs and CI. `install.sh --link` and `--copy` now take `shell/` as the source.
- README shortened; screenshots of the desktop, Control Center and launcher added.

### Fixed
- Post-install hint now says `qs` (plain `qs -c quickshell` does not find the config).

### Added
- Unit tests for `shell/tools/settings-backup.py` (`python3 -m unittest discover -s tests -v`), run in CI.
- Issue and pull request templates, `SECURITY.md`, this changelog.
