# Floating hover dock — design (approved 2026-11-25)

## Intent

The user wants the **dock window only** to become floating and to stop taking up permanent screen space. The bar style, launcher, and niri window layout are explicitly out of scope: "только окно дока ничего больше". The dock is always enabled, but is only drawn while the pointer is over an invisible strip along the bottom edge.

## Goals

- The dock surface is detached from the bottom edge: a visible gap of about 12 px, centered horizontally, with the existing `GlassSurface` look.
- An invisible ~12 px hover strip along the full bottom edge reveals the dock. Leaving the strip and the dock hides it after about 300 ms.
- The dock is always enabled: no on/off switch in the control-center page, and `DockConfig.enabled` no longer gates visibility.
- No `exclusiveZone` is reserved, so ordinary windows do not jump when the dock appears or disappears.

## Non-goals

- No change to `BarConfig.style`, bar geometry, bar module order, or bar blur regions.
- No change to niri configuration or window-floating actions.
- No change to `AppLauncher.qml`, its ranking/frecency, `usage.json`, or its running markers.
- No new IPC target and no keyboard focus stealing.

## Anti-goals

- Two separate windows whose hover handoff can flicker.
- A permanently visible strip/handle: the user chose a fully invisible hover zone.
- Rewriting the user's runtime `dock-config.json`: the `enabled` field stays in the schema for compatibility but is ignored.

## Constraints

- Work in the existing Quickshell config style: `PanelWindow`, `Region` mask, `MouseArea { hoverEnabled: true }`, `Timer`, and animation behaviors as used by `Osd.qml`.
- Dock contents remain the resolved pinned applications; with no pins there is nothing to draw, and the settings page keeps an explanatory hint.
- Control-center page `contentCount("dock")`, the `activateFocused` mapping, and `CCDockPage.qml` must stay consistent after the enable switch is removed.
- Local delivery only via fast-forward merge into `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell`; no push; `ui-style.json` and pre-existing `*.bak-*` files untouched.
- The earlier spec `2026-11-25-bar-frames-and-dock-design.md` said "no autohide" — this spec supersedes that part.

## Approaches

1. **Single transparent `PanelWindow` with a `Region` mask (chosen).** The window spans the bottom edge with `exclusiveZone: 0`; a full-width 12 px `MouseArea` is always present, and the floating `GlassSurface` is masked into the same window and offset from the edge. Advantages: the pointer never crosses a window boundary between strip and dock, and the mask keeps clicks outside both from being intercepted. Cost: one slightly taller transparent window that is always mapped, with input limited by the mask.
2. **Two windows: a hover strip plus a separate dock window.** Cleaner conceptual separation, but moving the pointer from strip to dock crosses two Wayland surfaces, requiring careful handoff to avoid flicker. Rejected.
3. **Permanently visible thin strip or handle.** Easier to discover, but the user explicitly chose an invisible zone. Rejected.

## Decisions made here

- Hover strip: 12 px tall, full width, at the bottom edge; `hoverEnabled: true`, `onEntered` reveals immediately.
- Hide delay: ~300 ms after leaving both the strip and the dock surface; hovering the surface cancels the timer.
- Floating gap: ~12 px between the dock surface and the bottom edge; reveal/hide animated via `anchors.bottomMargin`, `opacity`, and `scale`.
- `WlrLayershell.keyboardFocus: WlrKeyboardFocus.None`; `exclusiveZone: 0`.
- `DockConfig.enabled` remains in the version-1 JSON schema and is ignored; no config rewrite, no `setEnabled()` use.
- Settings page loses the enable row: `contentCount("dock")` = `1 + Math.min(8, DockConfig.availableApps.length)`; index 0 cycles icon size, indices 1–8 toggle pins.
- The hint in `CCDockPage.qml` is shown whenever `DockConfig.resolvedPins.length === 0`.
- Verification: structural assertions with RED→GREEN, full-tree `qmllint`, isolated `qs` smoke runs, byte comparison with the live checkout; final visual judgement by the user after restarting Quickshell.

## Left to the builder

- Exact spacing constants and animation durations within the ranges above.
- Whether to keep the unused `setEnabled()` helper (default: keep it for API compatibility, simply stop calling it).
- Test scaffolding location and the shape of the smoke cases; no QML unit-test harness exists in the repo.
