# Obsidian Glass Shell Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the shell's ad-hoc glass rectangles with one obsidian glass component and Theme-owned tokens, without changing behavior.

**Architecture:** `Theme.qml` gains four derived tokens plus an `obsidian` preset. New `GlassSurface.qml` renders shadow → base/rim → top glow → optional sheen → content in one place. Top-level surfaces switch to it; small token-driven inners inherit the new palette automatically.

**Tech Stack:** Quickshell QML (QtQuick), `qmllint`, `qs -p`, `qs ipc call`, JSON config files.

**Spec:** `docs/superpowers/specs/2026-11-24-obsidian-glass-shell-design.md`

## Global Constraints

- Follow the `quickshell-qml` skill: root-level functions/ids, `required property var modelData` in delegates, `Layout.*` inside layouts, no `~` paths, and `qs -p` smoke after QML edits.
- `uiStyleVersion` stays `2`; no new persisted config fields.
- `glassEnabled === false` must keep producing flat, usable surfaces from `bg`/`surface`, never invisible panels.
- Do not change launcher ranking/frecency, IPC target names, geometry, bar module order, or control-center page logic. CC page/card backgrounds keep their existing bindings and inherit the new `Theme` tokens automatically; they are not migrated to `GlassSurface`.
- Do not repair unrelated known issues (`ThemeMenu` no-op `setTheme`, orphan QML files, `AudioPopup.streamNodes` warnings).
- Work on a local branch `feature/obsidian-glass`; commit after every task; do not push.
- Back up `~/.config/quickshell/ui-style.json` before Task 1 and restore it only on explicit rollback.
- Reusable smoke check for any task that must run the shell:

```bash
tmp=$(mktemp -d /tmp/opencode/qs-XXXXXX)
cp -a "$PWD"/. "$tmp"/
mkdir -p "$tmp/config/quickshell"
# copy any config under test into "$tmp/config/quickshell/" here
XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache" timeout 15 qs -p "$tmp" > "$tmp/out.log" 2> "$tmp/err.log" || true
grep -E "Error:|TypeError|ReferenceError" "$tmp/err.log" || echo "no new runtime errors"
```

Pass means no diagnostics beyond the known `AudioPopup streamNodes`, notification-registration, and `QQuickPen` warnings already present on master.

## Review Focus

- **`glassEnabled: false`** must still show usable flat panels. Pin with the Task 1 smoke using a temp config with `glassEnabled: false` and `glassPreset: ""`.
- **Custom slider state (`glassPreset: ""`)** must survive a reload; loading must not overwrite it with `obsidian`. Pin with the Task 1 temp config and re-read the JSON after smoke.
- **Bar styles `full` and `islands`** must both render, with no leftover inline highlight rectangles and no color-fade flicker. Pin with the Task 3 two-style smoke plus the `moduleId`/`GlassSurface` count check.
- **Hidden sheen must not animate**: control center and player must gate `sheenActive` on their own visibility. Pin with the Task 5 and Task 6 smoke plus grep of `sheenActive`.
- **Launcher width must remain 600 when visible** after the surface swap. Pin with the Task 4 structural check of `Math.min(600, parent.width - 80)` plus an IPC `launcher toggle` smoke.

---

### Task 1: Obsidian tokens, preset and config

**Files:**
- Modify: `Theme.qml:138-284`
- Modify: `ui-style.default.json`
- Modify (outside repo, backed up): `~/.config/quickshell/ui-style.json`

**Interfaces:**
- Produces: `Theme.glassEdge`, `Theme.glassInnerGlow`, `Theme.glassDepthShadow`, `Theme.glassPanelSoft` (readonly colors), and `Theme.applyGlassPreset("obsidian")`.
- Consumes: existing `Theme.mix()`, `Theme.glassAlpha()`, `_tint`, `glassBorderStrength`, `glassHighlightStrength`, `glassOpacity`, `surface`, `accent`, `accent2`.

- [ ] **Step 1: Add the obsidian preset**

In `applyGlassPreset(id)` add a branch for `"obsidian"` with exactly `{ opacity: 0.86, tint: 1.45, highlight: 1.15, border: 1.35 }`. Keep `light`, `balanced`, `strong` and the unknown-id fallback to `balanced` unchanged.

- [ ] **Step 2: Add derived glass tokens**

After `glassShadow` (`Theme.qml:284`) add readonly colors with these exact formulas, all derived from the active palette:
  - `glassEdge` = `mix(accent, accent2, 0.35)` with alpha `min(0.75, 0.42 * glassBorderStrength * glassOpacity)`.
  - `glassInnerGlow` = `mix(white, accent, 0.72)` with alpha `min(0.55, 0.22 * glassHighlightStrength)`.
  - `glassDepthShadow` = `Qt.rgba(0, 0, 0, min(0.5, 0.34 * glassOpacity))`.
  - `glassPanelSoft` = `mix(surface, accent, 0.24 * _tint)` with `glassAlpha(0.24)`.
When `glassEnabled === false`, edge/glow/shadow must be `"transparent"` and `glassPanelSoft` must be `surface`.

- [ ] **Step 3: Fix preset migration**

In `applyUiStyleText` replace the unconditional `if (obj.glassPreset !== undefined)` assignment with: assign `String(obj.glassPreset)` when the key exists; otherwise set `obsidian`. Explicit `""` (custom sliders) and explicit `"balanced"` must survive unchanged.

- [ ] **Step 4: Update default config**

Write `ui-style.default.json` with `uiStyleVersion: 2`, `glassEnabled: true`, `glassOpacity: 0.86`, `glassTint: 1.45`, `glassHighlightStrength: 1.15`, `glassBorderStrength: 1.35`, `glassBlur: false`, `sheenEnabled: true`, `glassPreset: "obsidian"`.

- [ ] **Step 5: Migrate the machine config**

Copy `~/.config/quickshell/ui-style.json` to `~/.config/quickshell/ui-style.json.bak-obsidian`, then give it the same values as the default config. It currently contains `glassEnabled: false` and `glassPreset: "light"`, so both must change for obsidian to appear.

- [ ] **Step 6: Verify**

Run: `qmllint Theme.qml` and `python3 -m json.tool ui-style.default.json >/dev/null && python3 -m json.tool ~/.config/quickshell/ui-style.json >/dev/null`
Expected: no lint output; both JSON files parse.
Then run the Global Constraints smoke twice, once with the migrated config copied into the temp config dir and once with `{"uiStyleVersion":2,"glassEnabled":false,"glassPreset":"","glassOpacity":0.75,"glassTint":0.7,"glassHighlightStrength":0.55,"glassBorderStrength":0.6,"glassBlur":false,"sheenEnabled":true}`; after the second run confirm the temp JSON still has `glassPreset: ""`. Expected: no new runtime errors, no overwrite.

- [ ] **Step 7: Commit**

```bash
git add Theme.qml ui-style.default.json
git commit -m "feat(theme): add obsidian glass preset and derived tokens"
```

---

### Task 2: GlassSurface component

**Files:**
- Create: `GlassSurface.qml`

**Interfaces:**
- Consumes: `Theme.glassPanel`, `Theme.glassEdge`, `Theme.glassInnerGlow`, `Theme.glassDepthShadow`, `Theme.glassPanelSoft`, `Theme.glassEnabled`, `Theme.sheenEnabled` from Task 1.
- Produces: `GlassSurface` with `base`, `edge`, `innerGlow`, `radius`, `borderWidth`, `elevated`, `highlight`, `sheen`, `sheenActive`, `sheenDuration`, `sheenPause`, `sheenOpacity`, `animateColor`, and a `default property alias` for children.

- [ ] **Step 1: Write the component**

Create an `Item` root with the exact public API above and these defaults: `base: Theme.glassPanel`, `edge: Theme.glassEdge`, `innerGlow: Theme.glassInnerGlow`, `radius: 20`, `borderWidth: 1`, `elevated: true`, `highlight: true`, `sheen: false`, `sheenActive: true`, `sheenDuration: 8000`, `sheenPause: 4500`, `sheenOpacity: 0.55`, `animateColor: false`. Layers in z order: (1) shadow rectangle using `glassDepthShadow`, visible only when `elevated && Theme.glassEnabled`; (2) base rectangle with `radius`, `base`, `edge`, `borderWidth`; (3) top gradient from `innerGlow` to transparent, visible only when `highlight && Theme.glassEnabled`; (4) clipped diagonal sheen using `Theme.glassHighlightSoft` at `sheenOpacity`, visible only when `sheen && Theme.glassEnabled && Theme.sheenEnabled`, with a `SequentialAnimation` of `sheenDuration` ms sweep and `sheenPause` ms pause running only when `sheenActive`; (5) `Item` holding `default property alias` children above the layers. Put `Behavior on color`/`border.color` on the base layer with `enabled: root.animateColor`; never add color animations to the islands. Do not assume a `Layout` parent.

- [ ] **Step 2: Verify**

Run: `qmllint GlassSurface.qml`
Expected: no lint diagnostics.

- [ ] **Step 3: Commit**

```bash
git add GlassSurface.qml
git commit -m "feat(ui): add shared GlassSurface component"
```

---

### Task 3: Migrate the bar

**Files:**
- Modify: `shell.qml:112-622`

**Interfaces:**
- Consumes: `GlassSurface` API from Task 2; `Theme.glassIsland`, `Theme.glassEdge`, `Theme.glassInnerGlow`.

- [ ] **Step 1: Replace `monoBarBg`**

Replace its `Rectangle` with `GlassSurface` keeping `id`, anchors/margins, `height`, `radius`, `opacity`, `visible`, `z: -1`, and every existing `Behavior`. Set `base: Theme.glassPanel`, `edge: Theme.glassBorder`, `elevated: true`, `highlight: BarConfig.style !== "full"`, `borderWidth: BarConfig.style === "full" ? 0 : 1`. Delete the inline highlight rectangle; do not add color animations.

- [ ] **Step 2: Replace all nine islands**

Convert `wsIsland`, `mprisIsland`, `centerIsland`, `volIsland`, `sysIsland`, `layoutIsland`, `netIsland`, `trayIsland`, `powerIsland` to `GlassSurface`. Keep each `moduleId`, anchors, widths, `radius`, every `Behavior` block, and the module child (`wsRow`, `MprisModule`, etc.). Set `base: BarConfig.style === "islands" ? Theme.glassIsland : "transparent"`, `edge: BarConfig.style === "islands" ? Theme.glassEdge : "transparent"`, `elevated` and `highlight` true only for islands, `animateColor: false`. On `mprisIsland` only, override `innerGlow` with the existing media-accent expression from `shell.qml:254`. Delete the nine inline highlight rectangles.

- [ ] **Step 3: Verify**

Run: `qmllint shell.qml`
Expected: no lint diagnostics.
Run: `grep -c 'GlassSurface {' shell.qml` → `10`; `grep -c 'moduleId:' shell.qml` → `9`; `grep -c 'Theme.glassHighlight' shell.qml` → `0`.
Run the Global Constraints smoke twice with temp `bar-config.json` copies using `style: "full"` and `style: "islands"`. Expected: no new runtime errors in either style.

- [ ] **Step 4: Commit**

```bash
git add shell.qml
git commit -m "feat(bar): render bar surfaces with GlassSurface"
```

---

### Task 4: Migrate the launcher surface

**Files:**
- Modify: `AppLauncher.qml:548-617`

**Interfaces:**
- Consumes: `GlassSurface` API; `Theme.glassBorderStrong`.

- [ ] **Step 1: Replace the launcher background**

Replace the background `Rectangle` inside `launcherBox` with `GlassSurface`, preserving `anchors.fill: parent`, `radius: 14`, `opacity`, `scale`, `transformOrigin: Item.Bottom`, and the opacity/scale/color behaviors (set `animateColor: true` to keep the color fades). Set `base: Theme.glassPanel`, `edge: Theme.glassBorderStrong`, `elevated: true`, `highlight: true`. Delete the three inline highlight rectangles. Keep `launcherBox.width: Math.min(600, parent.width - 80)` and all search/result rectangles unchanged.

- [ ] **Step 2: Verify**

Run: `qmllint AppLauncher.qml`
Expected: no lint diagnostics.
Run: `grep -n 'Math.min(600, parent.width - 80)' AppLauncher.qml` → still present.
Run the Global Constraints smoke with `qs -p <tmp> ipc call launcher toggle` added after startup. Expected: no new runtime errors and the toggle succeeds.

- [ ] **Step 3: Commit**

```bash
git add AppLauncher.qml
git commit -m "feat(launcher): use GlassSurface for launcher panel"
```

---

### Task 5: Migrate the control center panel

**Files:**
- Modify: `ControlCenter.qml:1084-1158`

**Interfaces:**
- Consumes: `GlassSurface` API; `Theme.glassBorderStrong`, `Theme.glassHighlightSoft`.

- [ ] **Step 1: Replace the panel background**

Replace the `panel` `Rectangle` with `GlassSurface`, preserving `id`, `x`, `y`, `width`, `height`, `radius: 20`, `opacity`, `scale`, and all Behavior blocks. Set `base: Theme.glassPanel`, `edge: Theme.glassBorderStrong`, `elevated: true`, `highlight: true`, `animateColor: true`, `sheen: true`, `sheenActive: root.visible`, `sheenDuration: 8000`, `sheenPause: 4500`, `sheenOpacity: 0.55`. Delete the two inline highlight rectangles and the existing `panelSheen` block; the component owns the sheen. Keep the drag area, its `z: 2`, and any header `z: 3` fix unchanged.

- [ ] **Step 2: Verify**

Run: `qmllint ControlCenter.qml`
Expected: no lint diagnostics.
Run: `grep -n 'sheenActive: root.visible' ControlCenter.qml` → present; `grep -c 'panelSheen' ControlCenter.qml` → `0`.
Run the Global Constraints smoke with `qs -p <tmp> ipc call controlcenter toggle` added. Expected: no new runtime errors and the toggle succeeds.

- [ ] **Step 3: Commit**

```bash
git add ControlCenter.qml
git commit -m "feat(controlcenter): use GlassSurface for main panel"
```

---

### Task 6: Migrate the five popups

**Files:**
- Modify: `AudioPopup.qml`, `NetworkPopup.qml`, `PlayerPopup.qml`, `CalendarPopup.qml`, `WeatherPopup.qml`

**Interfaces:**
- Consumes: `GlassSurface` API; `Theme.glassBorderStrong`, `Theme.mediaAccent`, `Theme.accent`.

- [ ] **Step 1: Replace each popup background**

In each file replace the top-level background `Rectangle` with `GlassSurface`, preserving its `id` (if any), anchors/geometry, `radius`, `opacity`, `scale`, `transformOrigin`, and all Behavior blocks. Set `base: Theme.glassPanel` (use `Theme.glassPanelStrong` only if the original did), `edge: Theme.glassBorderStrong`, `elevated: true`, `highlight: true`, and `animateColor: true` where a color fade existed. Delete the inline top-highlight rectangles now provided by the component.

- [ ] **Step 2: Preserve PlayerPopup specifics**

On `playerCard` set `edge: root.player && root.player.isPlaying ? (Theme.mediaAccentActive ? Theme.mediaAccent : Theme.accent) : Theme.glassBorderStrong`, `sheen: true`, `sheenActive: root.visible`, `sheenDuration: 6500`, `sheenPause: 3200`, `sheenOpacity: 0.7`, and `animateColor: true`. Delete its inline `playerSheen` block; the component now reproduces the same sweep timing and opacity.

- [ ] **Step 3: Verify**

Run: `qmllint AudioPopup.qml NetworkPopup.qml PlayerPopup.qml CalendarPopup.qml WeatherPopup.qml`
Expected: no lint diagnostics.
Run: `grep -n 'sheenActive: root.visible' PlayerPopup.qml` → present.
Run the Global Constraints smoke with each popup's IPC toggle from `README.md:156-164`. Expected: no new runtime errors beyond the known `AudioPopup streamNodes` warning.

- [ ] **Step 4: Commit**

```bash
git add AudioPopup.qml NetworkPopup.qml PlayerPopup.qml CalendarPopup.qml WeatherPopup.qml
git commit -m "feat(popups): use GlassSurface for popup backgrounds"
```

---

### Task 7: Migrate menus, OSD and notifications

**Files:**
- Modify: `ClipboardMenu.qml`, `ThemeMenu.qml`, `PowerMenu.qml`, `Osd.qml`, `NotificationPopup.qml`

**Interfaces:**
- Consumes: `GlassSurface` API; `Theme.glassPanelStrong`, `Theme.glassBorder`, `Theme.red`.

- [ ] **Step 1: Replace menu/OSD backgrounds**

In `ClipboardMenu.qml`, `ThemeMenu.qml`, `PowerMenu.qml`, and `Osd.qml` replace the top-level background `Rectangle` with `GlassSurface`, preserving geometry, `radius`, opacity/scale behaviors, and set `base: Theme.glassPanel`, `edge: Theme.glassBorderStrong`, `elevated: true`, `highlight: true`, `animateColor: true` where a color fade existed. Delete inline highlight rectangles. Do not touch `ThemeMenu`'s buttons or geometry.

- [ ] **Step 2: Replace notification cards**

In `NotificationPopup.qml` convert the `Repeater` delegate `Rectangle` to `GlassSurface`, keeping `required property var modelData`, `notifId`, `width`, `radius: 12`, `implicitHeight`, and its `MouseArea`. Set `base: Theme.glassPanelStrong`, `edge: modelData.urgency === 2 ? Theme.red : Theme.glassEdge`, `elevated: true`, `highlight: false` (small cards).

- [ ] **Step 3: Verify**

Run: `qmllint ClipboardMenu.qml ThemeMenu.qml PowerMenu.qml Osd.qml NotificationPopup.qml`
Expected: no lint diagnostics.
Run: `grep -n 'required property var modelData' NotificationPopup.qml` → still present.
Run the Global Constraints smoke with `clipboard`, `thememenu`, `powermenu` IPC toggles. Expected: no new runtime errors beyond known notification warnings.

- [ ] **Step 4: Commit**

```bash
git add ClipboardMenu.qml ThemeMenu.qml PowerMenu.qml Osd.qml NotificationPopup.qml
git commit -m "feat(menus): use GlassSurface for menu and notification cards"
```

---

### Task 8: Obsidian preset button and final verification

**Files:**
- Modify: `controlcenter/CCColorsPage.qml:263-299`

**Interfaces:**
- Consumes: `Theme.applyGlassPreset("obsidian")` from Task 1.

- [ ] **Step 1: Add the preset button**

Add `{ id: "obsidian", label: "Обсидиан" }` to the glass-preset `Repeater` model and change the delegate width from `(glassTuneCol.width - 16) / 3` to `(glassTuneCol.width - 24) / 4` so four buttons with the existing `spacing: 8` fit. Keep the existing `active` binding and `Theme.applyGlassPreset(modelData.id)` click handler unchanged.

- [ ] **Step 2: Full verification**

Run: `qmllint` over all QML files (`find . -path ./.git -prune -o -name '*.qml' -print0 | xargs -0 qmllint`) and confirm zero non-zero exits and zero `Error:` diagnostics.
Run the Global Constraints smoke with the final tree. Confirm `qs -p <tmp> ipc call launcher toggle`, `controlcenter toggle`, and `clipboard toggle` all succeed and no new runtime errors appear.
Confirm `glassEnabled: false`, `sheenEnabled: false`, and custom-slider configs from Review Focus still produce usable surfaces.
Restore nothing automatically: leave the machine config in obsidian mode and ask the user to visually confirm the look.

- [ ] **Step 3: Commit**

```bash
git add controlcenter/CCColorsPage.qml
git commit -m "feat(settings): expose obsidian glass preset"
```
