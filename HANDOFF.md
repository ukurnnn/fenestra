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
