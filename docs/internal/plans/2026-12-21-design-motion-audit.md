# Fenestra: audit and phased improvement plan

Baseline: `codex/glass-polish` at `14bfb146de1e35dd825738b1953692aaa68d1216`.
Scope: Quickshell shell, controls, configuration, tests. No wallpaper, Niri integration/patch, shader binary, greeter, or master changes.

## Findings (source audit, not a measured benchmark)

| Area | Evidence | Risk / opportunity |
|---|---|---|
| Architecture | `shell/ControlCenter.qml`: 3,123 lines, 13 page loaders, global state, command processes, keyboard dispatch and shell interactions. `shell/shell.qml`: 1,071 lines with repetitive island layouts. | A change to a page or a new focusable control requires editing several places; extract page descriptors and navigation gradually. |
| Design | `Theme.qml` centralizes palette and Material tonal colors; `GlassSurface.qml` selects native shader/fallback and preserves the three materials. `CCTile`, `CCTileGrid` and section tabs are already shared components, but many page buttons still draw their own colors, radii and hover states. | Consolidate controls incrementally, not a visual rewrite. Keep the existing Glass refraction path and solid Material/Classic. |
| Motion | 323 explicit duration declarations in production QML (including the glass sweep and pause). Spring behavior and glass sheen were tied together, with no global reduced-motion preference. | A single timing policy plus an opt-in low-motion mode improves consistency and accessibility without changing the existing default look. |
| Performance | `ControlCenter` keeps visited pages warm and releases them after 15 seconds hidden; audio/network popup polling is visibility-gated. `NiriService` already uses an event stream. `SystemStats` samples via a subprocess every second for graph history, `NetworkModule` polls every 3 s, `CavaModule` redraws at up to 60 Hz while active. | Measure idle vs open CPU, wakeups and frame times before changing intervals. Avoid throwing away history or making media stale. Disable decorative animations in reduced mode. |
| Functionality | Launcher, clipboard, notification history, audio/network, widgets, profile backups and IPC already exist. `ControlCenter` has hard-coded per-page key navigation; `Theme.saveUiStyle` writes asynchronously and directly to the watched JSON file. | Prioritize reliability, keyboard navigation and atomic/coalesced writes over duplicate new features. |
| Regression coverage | Python unit tests, QML lint workflow, a headless overlay IPC test and optional glass runtime checks already exist. | Add style/motion matrix checks and screenshot baselines on a real compositor, including scale and light/dark palettes. |

## Ordered work

1. **P0 — shared design/motion contract (this branch).** Put common durations and tile geometry in Theme, preserve existing timing in normal mode, expose a persistent Reduce motion setting and IPC commands. Keep opacity/color/shape rules and all style IDs intact. In reduced mode eliminate timed UI interpolation and hover scale, gate springs and decorative shader sweep; retain data timers, static glass and live media visualizer.
2. **P0 — regression validation.** Extend headless IPC tests to toggle motion, switch every style and open/close overlays; test preference validation in the backup sanitizer. On real Niri run the manual matrix below before merging.
3. **P1 — reusable interaction components.** Extract a style-aware toggle, slider, icon button, settings row and focus affordance; replace duplicated implementations one page at a time. Each replacement must preserve mouse/keyboard behavior, RU/EN texts, focus indication and Material/Glass/Classic contrast.
4. **P1 — Control Center architecture.** Separate page descriptor registry (id, label, parent, loader, search terms, action/focus metadata) from window, service commands and visual components. Replace numeric navigation indices with row/column metadata. Start with General/Colors, then service pages; keep every IPC name and page id compatible.
5. **P1 — configuration reliability.** Make writes to watched JSON transactional (temporary file + atomic rename); coalesce slider updates and queue last-write-wins while a save process is running. Test fast style/preset changes, import, reset and restart.
6. **P2 — performance.** Profile normal and reduced modes on idle desktop, playing media, launcher search, Control Center and Dock. Record CPU/GPU usage, resident memory, process wakeups and p95 frame time at 60/120 Hz. Then tune polling, shader work and lazy loading only where data shows a bottleneck. Retain SystemStats history and Niri event updates.
7. **P2 — user-facing polish.** Theme Studio with preview and contrast warnings, better keyboard search, editable quick tiles and responsive narrow-screen layouts. Build on existing functionality rather than replacing it.

## Manual acceptance matrix (not executed in the development container)

- On Glass, Classic and Material: open launcher and Control Center; navigate General/Colors; open audio/network/calendar/player; exercise Dock and OSD. Repeat with Reduce motion on/off and light/dark Matugen palettes.
- With reduced motion on: no hover growth, spring oscillation or moving sheen; selection, focus, static glass edges and text remain visible; switching styles doesn't reset the preference. Check that overlays still accept input immediately.
- Toggle setting by mouse and keyboard (Control Center → General → Settings → Reduce motion); restart shell and verify persistence. Export/import a theme and validate the setting is restored; missing/invalid legacy values default to normal.
- At 100%, 125%, 150% scaling and a narrow display, check wrapping, clipping and keyboard navigation. At 60 and 120 Hz compare normal mode to baseline screenshots/frame captures. No claim of measured speedup until profiled on real hardware.
