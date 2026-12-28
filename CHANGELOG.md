# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## 0.5.0 (in preparation)

### Added
- Preview one-time and synchronized application palettes, keep private include backups and export Alacritty colors.
- Drag panels to edges and use alignment guides, undo, redo and per-item reset in Layout Studio.
- Search approved folders and optionally include clipboard results. Page through combined results and see matched characters.
- Configure dock magnification, inspect running windows and open per-pin actions with a right-click. Reduced motion disables magnification.
- Show active microphone capture, delayed bar hints and compact feedback for wireless actions.
- Optional native Liquid Glass refraction for compatible Niri builds, with a fallback for other compositors. ([#53](https://github.com/ukurnnn/fenestra/pull/53), [#55](https://github.com/ukurnnn/fenestra/pull/55))

### Changed
- Reorganize Settings navigation and page controls, and clarify manual opacity in Glass. ([#54](https://github.com/ukurnnn/fenestra/pull/54), [#56](https://github.com/ukurnnn/fenestra/pull/56))
- Build Settings pages and navigation on first use, skip hidden bar meter animations and reduce the cost of checking for wallpaper changes. ([#57](https://github.com/ukurnnn/fenestra/pull/57))
- Reuse headset battery readings for up to 15 seconds when reopening the audio panel or Settings. Changing the output invalidates the reading.

### Fixed
- Keep local `.before-import-*` recovery directories when updating through the installer or Settings. Fresh installations still exclude the source checkout's personal data.

## [0.4.1] - 2026-12-25

### Added
- Unified, configurable Material motion profiles with a dedicated Animations page, preview, speed, intensity and reduced-motion options. ([#51](https://github.com/ukurnnn/fenestra/pull/51))
- Optional greeter palette sharing after explicit administrator-approved opt-in; follows committed Matugen colors without reading the desktop user’s home or changing authentication. See [greeter setup](greeter/README.md#follow-the-desktop-palette-opt-in).

### Changed
- Redesign left and right rails with upright clock/weather, compact paired audio and resource readings, readable network status, adaptive spacing and overflow at large scale.
- Make bar module drag-and-drop work across the entire tile, elevate Compact stats, simplify widget placement controls, refine Wi-Fi/Bluetooth and replace Theme Studio’s default view with My themes. ([#50](https://github.com/ukurnnn/fenestra/pull/50))
- Apply motion consistently to settings, widgets, the dock, launcher, notifications, popups and OSD while preserving input ownership.
- Avoid publishing unchanged compositor snapshots and updating unrelated model domains on layout changes; measured CPU/RAM improvements are not yet established.
- Improve desktop widget edge contrast and stable localized clock and statistics sizing.
- Refine Glass and Material desktop widgets with directional glass plates, legible accent readings and clearer clock hierarchy; retain Classic styling and placement.
- Make Settings navigation and search more compact and contextual; prioritize appearance controls and palette selection, enlarge the Layout Studio map, and simplify device and General pages.
- Refine launcher search hints, workspace overview cards, icon fallbacks and bar style controls at large interface scales.

### Fixed
- Refresh the launcher catalog after desktop entries change and hide confirmed orphaned PortProton shortcuts without deleting them.
- Release Wallpaper Studio even when dismissed before the first animation frame; honor global motion speed and profiles.
- Restore clipboard focus and reverse an unfinished close when opened from Settings.
- Warn when the lock helper exits unsuccessfully, including during DND, without claiming a secure lock state.
- Reconcile GUI update status after a successful terminal update or rollback; validate revision stamps and reject concurrent updates.
- Keep small bar text and status colors readable on light and dark Glass surfaces across all four edges; collapse empty tray surfaces and use meaningful idle labels.
- Preserve legibility of fallback Glass Settings and audio cards on contrasting backgrounds; fit power action labels at 150% scaling without altering hold-to-confirm behavior.
- Keep notification quick toggles, action labels, and profile descriptions within their cards at large text scales. Distinguish manual from effective DND without changing scheduling or focus rules.
- Show unobtrusive directional scroll cues for crowded docks without interfering with launch or reordering, and wrap capture descriptions at word boundaries.

## [0.4.0] - 2026-12-24

### Added
- [Wallpaper Studio](docs/WALLPAPERS.md): native animated wallpaper gallery with adaptive thumbnails, search, favorites, folder persistence, focused-output application, selected-image Matugen preview and awww/swww transitions. Open using `qs ipc call wallpaper toggle` or the launcher action; Super+W migration is optional. Previewing never changes the wallpaper or the saved palette. ([#46](https://github.com/ukurnnn/fenestra/pull/46))
- [App themes](docs/APP-THEMES.md): opt-in theme generation and palette following for Kitty, GTK 3/4, Neovim, Chromium and Firefox, with detection, previews and conservative rollback. Browser and Neovim themes require manual activation or reload; Firefox temporary themes do not survive restart. ([#45](https://github.com/ukurnnn/fenestra/pull/45))

### Changed
- Refresh the keyboard layout indicator on every bar edge with a compact, legible accent keycap, hover/press feedback and explicit unavailable state. ([#44](https://github.com/ukurnnn/fenestra/pull/44))
- Read sysfs backlight status directly rather than spawning a shell and `cat` every polling interval, preserving the existing refresh rate and write ordering.
- Stop CAVA animation scheduling when the waveform has settled or decayed to silence; continue the normal animation on changing input and recolor settled bars on theme changes.
- Run a one-shot MPRIS metadata grace period instead of a repeating paused-player heartbeat.

### Fixed
- Preserve track labels across short metadata gaps without changing player selection.
- Recover the CAVA reader after rapid pause/play or hide/show while the previous reader is still stopping; do not loop on ordinary failure.
- Cancel uncommitted widget drag/resize gestures when their output, dimensions or effective fractional window scale changes; keep saved placement intact.
- Close bar popups and release their keyboard grab when the invoking output disappears, rather than moving to another monitor.
- Limit bar popup input to the visible card and release exclusive keyboard focus after activation, so the first click reaches another bar button or application. Intentionally modal surfaces remain modal. ([#43](https://github.com/ukurnnn/fenestra/pull/43))

### Popup design
- Rework the media card with its source, artwork, track metadata, one seek timeline and capability-aware playback controls.
- Rework sound and device routing around real input/output endpoints and application streams; distinguish volume, microphone, brightness and keyboard layout in OSD feedback.
- Show a clear network connection summary, security and signal state, interface/IP and measured traffic; deduplicate nearby networks and target Wi-Fi actions at the Wi-Fi adapter even when Ethernet is active.
- Improve notification hierarchy, timestamps, urgency and duplicate counts; expose clipboard types, pinned items and privacy-preserving controls in a readable list.
- Explain power profiles and actions, preserve hold-to-confirm behavior, and show active palette/mode plus previews of all three interface styles.
- Give System Monitor a resource hierarchy, actual CPU history and peak, memory values and honest thermal availability; no new polling.
- Calendar and Weather visuals and logic remain unchanged.

### Settings usability
- Rename the visible settings panel to Settings / Настройки while preserving the `controlcenter` IPC target and legacy launcher search aliases.
- Separate the ordered Dock pins from a searchable application catalog, with explicit controls to pin, remove and reorder apps. Search by name and desktop ID, including apps beyond the initial result page.
- Make Theme Studio a live appearance editor with a representative desktop preview, saved-versus-draft comparison and persistent Apply/Cancel actions.
- Drag bar modules directly into insertion slots within and across sections, while retaining keyboard controls and cancellation without saving.
- Move and resize desktop widgets directly on the Layout Studio map using the existing placement, snapping and output-change safeguards.
- Redesign the Sound page with responsive endpoint rows, a media card, and application mixer; show active routes and preserve capability-aware controls.

### Sign-in and session lock
- Check the local quickshell PAM service before locking; report clearly when the screen is not locked rather than trapping the user behind a malformed configuration. Authenticate as the actual process user and distinguish PAM errors from rejected credentials.
- Redesign the optional greetd screen around a responsive Material-style palette, wallpaper contrast, bilingual sign-in, session selection and keyboard focus; require fresh input for additional authentication challenges.

### Verification
- [AMD Polaris hardware comparison](docs/benchmarks/efficiency-polaris-2026-12-23.md) records warm and first-open timings plus idle CPU/RSS/PSS, with raw samples and reproducible isolated harness. Results are one hardware comparison, not a universal performance claim.

## [0.3.0] - 2026-12-23

### Added
- [Layout Studio](docs/FENESTRA-NEXT.md#whats-included) shows the selected output and lets you arrange the desktop clock and resource widget across its full area, including bar and dock zones. Grid guides and snapping can be enabled separately; changing the grid does not move existing widgets. ([#34](https://github.com/ukurnnn/fenestra/pull/34))

### Changed
- Bar popups follow their invoking output and edge; the side rails respect module order. Desktop clocks and resource meters have clearer faces and readouts. ([#33](https://github.com/ukurnnn/fenestra/pull/33))
- [Capture Hub](docs/CAPTURE-AUDIO.md#capture) keeps the last successful screenshot or recording when a selection is canceled or a capture fails. Bluetooth and audio diagnostics distinguish missing tools from unavailable services or devices. The installer offers optional starter apps for missing desktop roles via `--apps`. ([#34](https://github.com/ukurnnn/fenestra/pull/34))
- The README now shows real desktop captures in its gallery and banner. ([#33](https://github.com/ukurnnn/fenestra/pull/33), [#36](https://github.com/ukurnnn/fenestra/pull/36))

### Fixed
- Updating a copied installation no longer treats bundled release metadata as a settings conflict. The Updates page displays release names when known; actual updates still compare installed and upstream commits. ([#33](https://github.com/ukurnnn/fenestra/pull/33), [#35](https://github.com/ukurnnn/fenestra/pull/35))
- Resize handles on manually positioned widgets now keep the opposite corner fixed and preserve placement on restart.
- Exporting settings and themes, launching helpers and loading packaged defaults now work from checkout paths containing spaces, `%` or `#`.
- A revision check requested while an update finishes is replayed automatically after its lock is released.
- Arch dependency resolution stops safely if repository metadata cannot resolve core packages, instead of treating them as AUR candidates; diagnostic and starter-app checks also distinguish runtime requirements from optional tools.
- Stop polling an empty desktop application catalog after the bounded startup retry budget, while still accepting applications added later.

## [0.2.0] - 2026-12-22

### Highlights
- First release supporting both **Niri and Hyprland** through a shared compositor interface. Hyprland 0.57.2 and Niri 26.04 were exercised in isolated nested sessions; other Wayland compositors have a reduced mode without compositor-specific window actions.
- Polish of the entire desktop, with Glass, Material UI and Classic preserved. Real background refraction of other windows remains an optional Niri-specific integration, not a required patch.

### Added
- Bilingual Control Center navigation, keyboard-first window/app/settings search, Workspace Overview with confirmed moves, and Theme/Layout Studios with preview and apply/cancel.
- Four-edge status bar and dock, attached Dynamic Island on all edges, three workspace-indicator styles and continuous selection animation; per-output bar/dock placement and saved profiles.
- Separate Pacman and Fenestra update pages. The in-shell updater checks the selected revision, preserves settings and verifies restart, with automatic recovery on failure and explicit rollback for supported copied installations.
- Declarative extensions and passive widgets with exact manifest approval; opt-in context/time-based automation with reversible actions, priorities, preview and manual overrides.
- Notification focus rules and DND, pinned/masked clipboard history with confirmed cleanup, recording/capture review, PipeWire graph audio controls and a countdown activity.
- Hyprland Lua shortcut/autostart example, compositor-aware dependency checks, optional independent greeter host, and portable HOME/XDG paths. New regression tests and full-display screenshots for both supported compositors.
### Added
- `shell/tools/profile.py`: save, apply and list named settings profiles (`save`, `apply`, `list`).
- `shell/tools/first-run.py`: terminal setup for style, bar layout and dock. Refuses to overwrite existing settings without `--force`.
- `shell/tools/niri-binds.py`: prints a Niri `binds` block for the IPC keybinds, with a choice of modifier.
- Tests for profiles, first-run and niri-binds; a test that checks the bar module list against `BarConfig.qml`.

### Changed
- Non-destructive Light/Dark switch independent of color scheme; Matugen uses the live wallpaper and handles muted palettes and tiny saturated accents more faithfully.
- Terminal installer is responsive and feature-aware, with noninteractive safety checks, backups and atomic updates. Neither compositor is installed or reconfigured automatically by the normal setup.
- More consistent control contrast, large-font layout, opening/closing motion and accessible interactions. Fewer network polling subprocesses and deferred overlay loading; benchmark notes distinguish software-render timings from physical GPU performance.
- Glass uses the preview’s lighting on transparent shell surfaces. The desktop background, media controls and theme colors stay unchanged.

### Fixed
- Language selector and close button hit targets no longer lose clicks to the drag strip. Focus, empty states and long lists remain usable with larger fonts and keyboard navigation.
- Workspace selection and brightness retain the user's most recent intent across slow IPC. Layout changes ignore unusable virtual keyboard keymaps. Crowded docks stay within usable output and all pins remain reachable.
- Rapid glass slider edits are no longer overwritten by stale saves; animation reversal and reduced motion preserve geometry and finish correctly.
- Updates and restore preserve settings links, backup files, private directory permissions and profile layouts. Cross-compositor window restores are safely refused.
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

[Unreleased]: https://github.com/ukurnnn/fenestra/compare/v0.4.1...master
[0.4.1]: https://github.com/ukurnnn/fenestra/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/ukurnnn/fenestra/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/ukurnnn/fenestra/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/ukurnnn/fenestra/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/ukurnnn/fenestra/releases/tag/v0.1.0
