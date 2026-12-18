# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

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
