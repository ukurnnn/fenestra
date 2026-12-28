# Fenestra 0.5.0 — codex/fenestra-050-studio

Base ff499ee (#58), includes 0875e20 (#57) and aad368f (master). Each section names its code commit. Verification uses isolated HOME/XDG, D-Bus and headless Wayland. No release or merge.

## Back up theme hooks and offer one-shot exports alongside sync · 9148a6589aef0936ec33d1cf7b95b6f6e89d8a63

Stage 1. Private content-addressed backups, separate configured vs installed detection, XDG exports, Alacritty TOML, filtered cards and one-shot action. 15 tests passed (test_app_theme_sync + test_app_theme_sync_ipc), including real Kitty/Neovim parsers, backup conflict and palette follow. Browser activation remains manual, no live browser profiles tested. Next: Studio history, alignment and reset.

## Add reversible Studio edits, panel edge drops and live guides · cc1ac0bb9750cad7137a455122b95b08ac4442f7

Stage 2. Bounded delta history, per-item geometry reset, bar/dock edge drag, distances and guide lines. 6 checks passed (map edit including fractional scale and panel undo, inspector and grid math). Preview captured on 1440x900 Sway. Panel marks still approximate group lengths. History is session-local. Next: launcher permissions and ranking.

## Scope launcher search to explicit grants and rank combined results · b11f4e3d1061774fbc26b215c5811e2a9b21866b

Stage 3. Local folder grants and revocation via /, opt-in clipboard, bounded name search, combined actions, escaped highlights, non-contiguous matching, paging and secondary actions. 8 tests passed (launcher files, catalog, roadmap incl. 26 QML assertions, freshness). No continuous file index. Queries may be partial at traversal budget. Next: dock geometry and window controls.

## Magnify dock artwork continuously over stable input cells · 4d6ba4ba600dc816c56cb4659d17ca2bc3c35491

Stage 4. Cosine falloff, integrated displacement, fixed cell hitboxes and edge origins. Added persisted strength/radius/speed, reduced motion gating, running counts, right-click menu and a single-frame exact-toplevel preview with list fallback. Tests passed: dock, overflow drag/wheel, picker, and 4-edge zoom/midpoint/reduced-motion/menu. 72 rendered frames captured with QtTest on Sway. No live compatible toplevel capture confirmed. Next: desktop activities, feedback and keyboard behavior.

## Surface active capture, wireless results and contextual bar hints · 973491b4f9caddbf3e4f1f86052e8d88c4f6b829

Stage 5. Passive delayed hints, network shortcut and rail volume wheel, activity-driven notch height, PipeWire input link filtering, OSD for network/Bluetooth and delayed busy status. 15 checks passed across network, sound/OSD, popup policy, island, keyboard, notch and feedback. Keyboard tests required a wtype seat. Island fixture now seeds shipped order rather than inheriting ignored files. Device state synthetic, no physical pairing/recording. Next: verify old updater, glass and process metrics.

## Recover pre-import snapshots left behind by the v0.4.1 updater · 9a153e2909e9ca4f07847b9351dd3fd56bfcac30

Stage 6 in progress. One-time recovery gated by old revision, current marker, validated rollback slot and idle updater. 38 updater/settings/maintenance tests passed, including synthetic follow-up recovery. Pending: exercise actual v0.4.1 GUI, CI, rendering and measurements.

## Project measured panel bounds and fix capture, keyboard and search behavior · 2a2e8d0f672cc47cd4e8a8711e7b0dad8110881b

Stage 6. Use the actual dock and bar rectangles on the Studio map, including the revealed position while hidden. Island groups remain schematic. Restore the first keyboard toggle, check both Dock switches, drop the sample login path, compact filtered results and restrict pointer input to the launcher surface. Preserve keyboard exclusivity until the launcher closes. A real Kitty window under nested Hyprland exposed keystrokes reaching the underlying terminal with OnDemand. Retested with a combined app and approved file query. Confirmed one actual ScreencopyView frame (hasContent) and fixed early capture and indicator teardown warnings. The preview is optional and identification must be unique. Offscreen pins skip zoom motion. Real pw-record reported isSink=false on the input stream. Use link direction and track the source too. A private PipeWire server using a null Audio/Source gave false, true, false, true, false for idle, record, mute, unmute and stop. A virtual node without an audio interface is excluded. No hardware microphone, Bluetooth pairing or system network was used.

Checks after changes. The four map tests, inspector and five overflow/zoom tests passed, including comparing projected dimensions with the enabled dock. Shipped defaults disable it, so the projection test enables it explicitly. Feedback, launcher roadmap, portability, shortcut and two-switch legibility checks passed. An extra clean-tree 1440×900 keyboard run timed out cancelling a Theme Studio preview. Isolated 1280×720 with the CI frame capture and the regular local run passed. Check GitHub Tests on the corrected branch. The first run on f088b4b caught the login path, Studio button order and a stale one-switch count.

Upgrade evidence on f088b4bebd79148a814a39fc0e154444fc752596. Started archived v0.4.1 (34ac7080b6a07977a6caa22e909494273655114e) in a fresh HOME, used the Shell updates page and wtype to confirm. Only the read-only discovery response was simulated and Git fetched the candidate from a local mirror. The old apply worker matched the tag byte-for-byte (SHA-256 be985442baee5533899d9a9213bfd2086ab590124e9292b180bab3e4ed9d6a5a). Checked the restarted GUI, revision marker, done state, importsRestored, dock edge/size, widget placement/grid and bar edge/style. Compared the saved profile, bar-config.json.bak and .before-import-first/widget-config.json byte-for-byte with the recovery slot. No manual copying after install.

[Native QA run 52219967579](https://github.com/ukurnnn/fenestra/actions/runs/52219967579) passed on f088b4b. The nested fenestra-liquid-glass-v2 build ran nine optics checks, including 192 edge and 192 floating samples at two scales. Measured normal shifts of +8/-12 px, +12/-12 px fullscreen and +8/-12 px after restore. Both the motion and fallback jobs passed. Also opened the shell on ordinary nested Niri and Hyprland. The final UI edits do not change the compositor patch.

### Short local comparison

Quickshell process on Sway headless 1440×900 at 60 Hz. Material, seven 48 px pins, same stubs, separate archived trees. One run per cell, 3 s warm-up, 10 s idle then 1 s settling and 7 s of QtTest pointer sweeps at about 30 Hz. CPU is user plus system time as percent of one core. PSS and RSS are median MiB from smaps_rollup sampled every 250 ms. Both outputs were virtual. The second used the real RX 590 GME render node for Sway and Qt Quick. No physical display session was measured.

| Renderer and load | CPU ff499ee → f088b4b | PSS | RSS |
| --- | ---: | ---: | ---: |
| Software idle | 1.60 → 1.40 | 140.86 → 149.99 | 209.23 → 219.18 |
| Software sweep | 4.28 → 6.71 | 137.52 → 140.43 | 204.02 → 208.85 |
| GPU idle | 4.80 → 2.50 | 257.19 → 243.43 | 401.37 → 391.40 |
| GPU sweep | 7.14 → 8.14 | 255.75 → 239.54 | 403.71 → 387.67 |

Interaction costs more CPU with magnification. Short runs include noise. Next, verify branch CI and capture the final permission and focus flow. Manual follow-up covers browser activation, physical peripherals and a physical multi-display session. No merge or release.

## Follow actual bar cells and scroll clipping in Layout Studio · 826e3ec36d77f3b80bc92dbedff0372a9d97e3d4

Stage 2 follow-up from final inspection. Removed the last fixed-length section markers. Horizontal, vertical and overflow views now project each visible module, using the real parent transform and viewport. The map releases its transform watchers when it is offscreen. The panel test covers four edges, hidden modules and a genuinely scrolled 150% bar. All six layout map and inspector tests passed on a clean private 1280×720 output, including an output switch and 1.25 scale. The new projection test also passed at 1440×900. Real Ctrl+Z and Ctrl+Y via wtype restored the original corner and then the precise dragged rectangle. Next, exercise the tagged GUI with a snapshot created by its actual settings importer.
