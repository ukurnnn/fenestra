# Fenestra 2.0 — roadmap checkpoint

The initial milestone started at master `8eebd88`; follow-up work includes master `4f73b16` (confirmed in-shell update), and this final roadmap pass. The original roadmap is a checklist, not a reason to rewrite working features. Existing Glass, Material UI, Classic, Theme/Layout Studio, workspace overview, Matugen, and Niri integration remain available.

| Direction | Result in this milestone | Remaining boundary |
|---|---|---|
| Notifications / focus | Grouped history, mute and scheduling retained; editable, persisted opt-in focus rules (app, workspace, monitor, Bluetooth, power), DND/private banners; actionable keyboard-accessible notification buttons and proper FDO replacement/close. | Notification content remains session-only. Physical Bluetooth devices were not used for tests. |
| Launcher / clipboard | Live Niri event-driven window results, ranked mixed search, explicit quick actions, safe arithmetic, precise record pins, optional filtered collection and on-demand raster thumbnails. | Secret filtering is best effort; separate raw clipboard watchers and image secrets are not covered. No arbitrary shell evaluation. |
| Capture / audio / Island | Real screen/window/region PNGs, silent MP4 recording, preview/open/copy and verified finalization; graph-based PipeWire classification, input/output and per-stream control; live activities for connected devices and actual operations. | No fake recording progress or audio recording; physical hardware not tested. |
| Profiles / sessions / automation | GUI for user profiles and reviewed workspace placement, confirmed restore with recovery snapshot, exact-app temporary dock suppression. Opt-in automation editor with dry preview, app/workspace/monitor/time triggers, priority, temporary style/motion/DND, pause, manual override and safe-mode disable. | General arbitrary program execution and permanent profile changes are deliberately not introduced; session restore does not launch/close apps or reproduce exact window geometry. |
| Theme Studio / widgets | Portable named appearance recipes, import preview with Apply/Cancel, keyboard-size controls and independent reset; actual edge/available display geometry. | Recipes cover the selected style/font/scale and fixed Studio palette (or keep current colors); exact color snapshot uses Colors export. |
| Lock screen | Style-aware authentication face, accessible password contrast and privacy-preserving battery/playback indicators. | Existing authentication unchanged; no PAM or real locking exercised. |
| Layout Studio / bar | Four-edge status bar, compact vertical rail, attached Dynamic Island and flowing workspace indicators. Independently choose actual outputs for bar and dock, save per-connector edge/visibility and dock size, with automatic fallback/return and screen-specific layout insets. | One bar and one dock may be placed on different displays; no duplicated bars on every display. Virtual mixed-scale output removal/return was tested under headless Sway; physical hotplug is not established. |
| Extensions v2 | Validated local JSON manifests, permissioned launcher aliases and five fixed widget renderers with bounded read-only data sources, Control Center and passive desktop placements, explicit approval and revocation on content change. | No third-party executable QML/native code, network or commands. Arbitrary executable plug-ins would require a separately designed sandbox. |
| Architecture / diagnostics | Shared Niri event stream, exact workspace IDs/focus, inspectable diagnostics, private safe mode and atomic recovery/rollback, lazy system monitor Canvas and overlay release. Reproducible private performance matrix: 24 trials, 144 page transitions, process CPU/RSS/PSS, IPC readiness, explicit lifecycle checks. | Software llvmpipe on a busy physical CPU host; not a controlled GPU, physical scanout, power or latency benchmark. No speedup or leak-free claim. |
| Installation / updates | Redesigned terminal setup, separate Pacman and Fenestra checks, explicit pinned in-shell update with verified restart, atomic recovery and rollback for copied default configs. | Linked/custom installations update manually. System packages and Niri are never modified by the shell updater. |
| Visual / accessibility | UI-family styling, restrained transitions, focus/hover/press controls, contrast tokens and reduced-motion behavior across three themes. | This is not a pixel-identical clone of Apple. Real window-background refraction still requires the optional Niri integration; stock Niri cannot sample foreign windows in QML. |

## Guides

- [Launcher and clipboard](LAUNCHER-CLIPBOARD.md)
- [Capture and audio](CAPTURE-AUDIO.md)
- [Profiles and sessions](PROFILES-SESSIONS.md)
- [Automation scenarios](AUTOMATION.md)
- [Extensions](EXTENSIONS.md)
- [Diagnostics and recovery](DIAGNOSTICS.md)
- [Studio presets and widget sizing](STUDIO-PRESETS.md)
- [Lock screen appearance](LOCK-APPEARANCE.md)
- [Configuration and bar edges](CONFIGURATION.md)
- [Per-monitor bar and dock placement](MONITOR-PLACEMENT.md)
- [Reproducible performance measurements](PERFORMANCE.md)

## Scope of the completed milestone

The planned 2.0 user-facing work is implemented within the supported boundaries above: extensible declarative widgets, opt-in shell scenarios, per-connector preferences, and reproducible performance checks. Executable third-party plugins, automatic execution of arbitrary commands, compositor-specific Apple-equivalent refraction, duplicated panels on every monitor and physical GPU/hotplug trials are separate future projects, not hidden claims of completion.

## Verification

The milestone is assembled from independent Astra worktrees and integrated before publishing. Unit tests, supported IPC scenarios and QML lint are run on the combined tree. Private nested Niri tests use separate XDG state, synthetic data and fake system services where appropriate; no user's desktop data, wallpaper or primary Niri configuration is modified. See the individual guides and test files for exact scenarios. GitHub CI does not establish physical display or hardware performance.

Update a copied default configuration directly in **Control Center → Fenestra updates**, or pull master in its existing separate checkout, stop Quickshell, and run `./install.sh --update`. See [update and rollback](FENESTRA-2.md#update-and-rollback); the former installation remains available for recovery. For linked installs, update the source checkout without replacing its files or user settings.
