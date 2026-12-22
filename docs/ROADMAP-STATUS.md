# Fenestra 2.0 — roadmap checkpoint

Baseline: master @ 8eebd88 (separate Pacman/Fenestra updates). This branch treats the original roadmap as a checklist, not a reason to rewrite working features. Existing Glass, Material UI, Classic, Theme/Layout Studio, workspace overview, Matugen, and Niri integration remain available.

| Direction | Result in this milestone | Remaining boundary |
|---|---|---|
| Notifications / focus | Grouped history, mute and scheduling retained; editable, persisted opt-in focus rules (app, workspace, monitor, Bluetooth, power), DND/private banners; actionable keyboard-accessible notification buttons and proper FDO replacement/close. | Notification content remains session-only. Physical Bluetooth devices were not used for tests. |
| Launcher / clipboard | Live Niri event-driven window results, ranked mixed search, explicit quick actions, safe arithmetic, precise record pins, optional filtered collection and on-demand raster thumbnails. | Secret filtering is best effort; separate raw clipboard watchers and image secrets are not covered. No arbitrary shell evaluation. |
| Capture / audio / Island | Real screen/window/region PNGs, silent MP4 recording, preview/open/copy and verified finalization; graph-based PipeWire classification, input/output and per-stream control; live activities for connected devices and actual operations. | No fake recording progress or audio recording; physical hardware not tested. |
| Profiles / sessions / automation | GUI for user profiles and reviewed workspace placement, confirmed restore with recovery snapshot, exact-app temporary dock suppression. User-authored focus rules are reversible. | General automatic execution or arbitrary profile changes are deliberately not introduced; session restore does not launch/close apps or reproduce exact window geometry. |
| Theme Studio / widgets | Portable named appearance recipes, import preview with Apply/Cancel, keyboard-size controls and independent reset; actual edge/available display geometry. | Recipes cover the selected style/font/scale and fixed Studio palette (or keep current colors); exact color snapshot uses Colors export. |
| Lock screen | Style-aware authentication face, accessible password contrast and privacy-preserving battery/playback indicators. | Existing authentication unchanged; no PAM or real locking exercised. |
| Layout Studio / bar | Persisted top/bottom/left/right status bar, compact vertical rail, overflow navigation and edge-aware dock/popups/diagram. | Side bar uses compact real labels/icons rather than rotating horizontal text. One configured bar edge per shell; individual per-monitor edge profiles are not implemented. |
| Extensions v1 | Validated local JSON manifest, versioned permission for launcher aliases to internal pages, explicit enable/disable and broker failure containment. | No third-party executable QML/native code in the shell process. Fully sandboxed out-of-process arbitrary widgets/modules remain a separate security project. |
| Architecture / diagnostics | Shared Niri event stream, exact workspace IDs/focus, inspectable diagnostics, private safe mode and atomic recovery/rollback, lazy system monitor Canvas release. | No claim of total crash recovery or GPU/memory reduction. Physical mixed-DPI/hotplug and longer measurements remain necessary. |
| Visual / accessibility | UI-family styling, restrained transitions, focus/hover/press controls, contrast tokens and reduced-motion behavior across three themes. | This is not a pixel-identical clone of Apple. Real window-background refraction still requires the optional Niri integration; stock Niri cannot sample foreign windows in QML. |

## Guides

- [Launcher and clipboard](LAUNCHER-CLIPBOARD.md)
- [Capture and audio](CAPTURE-AUDIO.md)
- [Profiles and sessions](PROFILES-SESSIONS.md)
- [Extensions](EXTENSIONS.md)
- [Diagnostics and recovery](DIAGNOSTICS.md)
- [Studio presets and widget sizing](STUDIO-PRESETS.md)
- [Lock screen appearance](LOCK-APPEARANCE.md)
- [Configuration and bar edges](CONFIGURATION.md)

## Verification

The milestone is assembled from independent Astra worktrees and integrated before publishing. Unit tests, supported IPC scenarios and QML lint are run on the combined tree. Private nested Niri tests use separate XDG state, synthetic data and fake system services where appropriate; no user's desktop data, wallpaper or primary Niri configuration is modified. See the individual guides and test files for exact scenarios. GitHub CI does not establish physical display or hardware performance.

For copied configurations, archive the commit with the shell path, not the subtree, to stamp the installed revision:

```bash
git fetch origin
git switch codex/fenestra-roadmap-complete
cp -a ~/.config/quickshell ~/.config/quickshell.bak.$(date +%Y%m%d-%H%M%S)
git archive HEAD shell | tar --strip-components=1 -xf - -C ~/.config/quickshell
```

Restart Quickshell. Do not overwrite another checked-out worktree; a separate clone is also supported. The backup remains available for rollback.
