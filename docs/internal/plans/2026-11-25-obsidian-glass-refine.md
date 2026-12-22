# Obsidian Glass Refine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the shell's obsidian glass read as neutral dark glass with real backdrop blur instead of the current accent-tinted flat film.

**Architecture:** `Theme.qml` gains accent-independent obsidian tokens used only when `glassPreset === "obsidian"`; `GlassSurface.qml` rebuilds the shadow/rim/glow/sheen layers using the same public API; each `PanelWindow` gets a gated `BackgroundEffect.blurRegion` covering its glass surfaces. Behavior, geometry and IPC stay untouched.

**Tech Stack:** Qt Quick / QML, Quickshell singletons and attached types (`Quickshell.Wayland`), niri 26.04 (`ext_background_effect_surface_v1`), `qmllint`, isolated `qs -p` smoke.

**Spec:** `docs/superpowers/specs/2026-11-25-obsidian-glass-refine-design.md`

## Global Constraints

- Do not change launcher ranking/frequency, IPC targets, window geometry, module order or control-center logic.
- Do not overwrite explicit runtime config values without user approval; the user approved flipping only `glassBlur` to `true`, with a backup.
- Keep `light`, `balanced`, `strong` and custom sliders (`glassPreset: ""`) on the old accent-derived recipe.
- Blur is gated by `Theme.glassEnabled && Theme.glassBlur` on every window.
- No push. Work on a new local branch `feature/obsidian-glass-refine` from current `master`; commit after each task.

## Review Focus

- **Custom sliders `glassPreset: ""`** must not silently become neutral obsidian — Task 1 pins the ternary to the exact string `"obsidian"` and smoke-tests an explicit `""` config.
- **`glassEnabled: false`** must keep the old opaque fallback and no blur region — Task 1 and Task 3 verify with a temp config.
- **`glassBlur: false`** must leave all `blurRegion` items null — Task 3 verifies the gate in the QML and the config-variant smoke.
- **Conditional popups** must not keep a blur region alive while hidden — Tasks 4 and 5 gate each Region item on the window's `visible` property.
- **NotificationCenter** is still a hardcoded `Rectangle` and would stay bright — Task 4 migrates only that panel to `GlassSurface`.

---

### Task 1: Neutral obsidian tokens

**Files:**
- Modify: `Theme.qml:270-291`
- Modify: `ui-style.default.json` (`glassBlur` only)

**Interfaces:**
- Consumes: `Theme.glassOpacity`, `Theme.glassTint` (not used by obsidian tokens), `Theme.glassHighlightStrength`, `Theme.glassBorderStrength`, `Theme.glassEnabled`, `Theme.glassPreset`, `Theme.glassAlpha(base, extra)`.
- Produces: readonly colors `glassObsidianBase`, `glassObsidianStrong`, `glassObsidianCard`, `glassObsidianRim`, `glassObsidianRimStrong`, `glassObsidianGlow`, `glassObsidianSheen`, `glassObsidianShadow`; all existing `glassPanel`, `glassPanelStrong`, `glassPanelSoft`, `glassCard`, `glassCardHover`, `glassIsland`, `glassBorder`, `glassBorderStrong`, `glassHighlight`, `glassHighlightSoft`, `glassEdge`, `glassInnerGlow`, `glassShadow`, `glassDepthShadow` resolve to them when `glassPreset === "obsidian"`, otherwise keep current accent-derived expressions.

- [ ] **Step 1: Create the working branch**

```bash
git checkout -b feature/obsidian-glass-refine
```

Expected: branch created from clean `master`.

- [ ] **Step 2: Add the obsidian token family in `Theme.qml`**

Exact values (do not derive from `accent`):

- RGB `#0b0d14`; base alpha `glassAlpha(0.82)`.
- Strong RGB `#12141d`; alpha `glassAlpha(0.90)`.
- Card RGB `#0f1119`; alpha `glassAlpha(0.72)`.
- Rim RGB `#c8cfdd`; alpha `Math.min(0.22, 0.14 * glassBorderStrength * glassOpacity)`.
- Rim-strong RGB `#dfe5f1`; alpha `Math.min(0.30, 0.20 * glassBorderStrength * glassOpacity)`.
- Glow RGB `#e8edf7`; alpha `Math.min(0.16, 0.12 * glassHighlightStrength)`.
- Sheen RGB `#f2f5fb`; alpha `Math.min(0.10, 0.07 * glassHighlightStrength)`.
- Shadow black; alpha `Math.min(0.55, 0.38 * glassOpacity)`.

- [ ] **Step 3: Switch the existing glass tokens by preset**

Use exactly `root.glassPreset === "obsidian"` as the condition. Map every token listed in Interfaces to its obsidian counterpart; preserve `glassEnabled ? ... : bg/surface/transparent` fallbacks. Leave all slider setters and `applyGlassPreset()` untouched.

- [ ] **Step 4: Set the default blur flag**

In `ui-style.default.json`, change only `glassBlur` from `false` to `true`.

- [ ] **Step 5: Verify static syntax and preset variants**

```bash
qmllint Theme.qml > /tmp/opencode/refine-task1-lint.txt 2>&1; echo "EXIT=$?"
grep -c 'Error:' /tmp/opencode/refine-task1-lint.txt
python3 -c "import json;d=json.load(open('ui-style.default.json'));assert d['glassBlur'] is True;print('DEFAULT_BLUR_OK')"
```

Expected: exit 0, `0` errors, `DEFAULT_BLUR_OK`. Then run the isolated smoke from Task 3's script with three temp configs (`glassPreset:"obsidian"`, `""`, `"balanced"`), no runtime edits. Expected: startup stderr contains no new errors; all three load.

- [ ] **Step 6: Commit**

```bash
git add Theme.qml ui-style.default.json
git commit -m "feat(theme): neutral obsidian glass tokens and blur default"
```

---

### Task 2: Rebuild the GlassSurface layers

**Files:**
- Modify: `GlassSurface.qml:27-119`

**Interfaces:**
- Consumes: all public properties from Task 1, unchanged; `Theme.glassHighlightSoft` for the sheen band.
- Produces: same public API and same layer order (`shadow → base → top glow → sheen → content`), with new visual defaults.

- [ ] **Step 1: Retune the shadow and base layers**

Existing shadow: `y: 8`, `height: parent.height`, `radius: root.radius + 2`, `color: Theme.glassDepthShadow`. Add one earlier `Rectangle` at `y: 3`, same width/height/radius, `color: Qt.rgba(0, 0, 0, Theme.glassDepthShadow.a * 0.5)`, `visible: root.elevated && Theme.glassEnabled`, `z: 0`; set the existing shadow to `z: 1` and shift the remaining layers up by one z (base 2, glow 3, sheen 4, content 5). Base stays a single `Rectangle` with `root.base`, `root.edge`, `root.borderWidth`; no new `clip`.

- [ ] **Step 2: Retune the rim and glow**

Keep `borderWidth: 1` at call sites. In `GlassSurface.qml`, add a 1 px top inset line using `Theme.glassObsidianRimStrong` only when `Theme.glassPreset === "obsidian"`, opacity 0.5, clipped to the base radius. Reduce the top glow height from `0.28` to `0.20` of the panel and use `root.innerGlow` with `opacity: 0.7` when obsidian, `1.0` otherwise.

- [ ] **Step 3: Retune the sheen**

Narrow the band from `0.22` to `0.14` of the width, lower its opacity by multiplying `root.sheenOpacity` by `0.7` when obsidian, and keep the existing `8000/4500` timing defaults and `sheenActive` gate.

- [ ] **Step 4: Verify**

```bash
qmllint GlassSurface.qml > /tmp/opencode/refine-task2-lint.txt 2>&1; echo "EXIT=$?"
grep -c 'Error:' /tmp/opencode/refine-task2-lint.txt
```

Expected: exit 0, 0 errors. Existing IPC smoke from Task 6 must still start with zero stderr.

- [ ] **Step 5: Commit**

```bash
git add GlassSurface.qml
git commit -m "feat(glass): deepen obsidian layers and calm the sheen"
```

---

### Task 3: Blur behind the bar

**Files:**
- Modify: `shell.qml:3-6` (import), `shell.qml:23-45` (attached property)

**Interfaces:**
- Consumes: `Theme.glassEnabled`, `Theme.glassBlur`; surface ids `monoBarBg`, `wsIsland`, `mprisIsland`, `centerIsland`, `powerIsland`, `trayIsland`, `netIsland`, `layoutIsland`, `sysIsland`, `volIsland` from `shell.qml`.
- Produces: one `BackgroundEffect.blurRegion` on `mainPanel` with ten child `Region`s, each `item` set to its surface only when the gate is true and `radius: <surface>.radius`.

- [ ] **Step 1: Add the import and attached region**

Add `import Quickshell.Wayland` to `shell.qml`. Inside `mainPanel`, add:

```qml
BackgroundEffect.blurRegion: Region {
    Region { item: Theme.glassEnabled && Theme.glassBlur ? monoBarBg : null; radius: monoBarBg.radius }
    // one identical line per island id listed in Interfaces
}
```

Do not alter any island geometry, anchors or module order.

- [ ] **Step 2: Verify lint and startup**

Run the same `qmllint` full-tree command as in Task 5 and the isolated smoke script with `glassBlur:true`. Expected: zero `Error:` diagnostics, zero new warnings, shell startup stderr empty of new messages.

- [ ] **Step 3: Commit**

```bash
git add shell.qml
git commit -m "feat(bar): add gated backdrop blur regions"
```

---

### Task 4: Blur behind launcher, control center and notification center

**Files:**
- Modify: `AppLauncher.qml:9-25` (attached property; region item `launcherBox`, radius 14)
- Modify: `ControlCenter.qml:9-19` (region item `panel`, radius 20)
- Modify: `NotificationCenter.qml:31-45` (migrate `centerBox` to `GlassSurface`), then attach its blur region (radius 16)

**Interfaces:**
- Consumes: `Theme.glassEnabled`, `Theme.glassBlur`; `NotificationCenter.centerBox` after migration.
- Produces: three gated blur regions, each `item: root.visible && Theme.glassEnabled && Theme.glassBlur ? <id> : null`.

- [ ] **Step 1: Attach blur to launcher and control-center windows**

Both files already import `Quickshell.Wayland`. Use the Task 3 pattern with one `Region` each, gated on `root.visible` (`launcher.visible` for the launcher window).

- [ ] **Step 2: Migrate `NotificationCenter.qml`**

Replace only the `Rectangle` at lines 31-45 with `GlassSurface`, keeping `id: centerBox`, all anchors, `width: 360`, `radius: 16`, `opacity` binding and existing content. Use `base: Theme.glassPanel`, `edge: Theme.glassBorderStrong`, `elevated: true`, `highlight: true`, `animateColor: true`. Remove the hardcoded `color`/`border.color` properties. Do not change notification data logic.

- [ ] **Step 3: Attach blur to the notification-center window**

Same pattern, `item: root.visible && Theme.glassEnabled && Theme.glassBlur ? centerBox : null`, `radius: centerBox.radius`.

- [ ] **Step 4: Verify**

`qmllint` the three files; run the isolated smoke with `launcher`, `controlcenter` IPC toggles. Expected: exit 0, no `Error:`, IPC exit 0, shell stderr unchanged.

- [ ] **Step 5: Commit**

```bash
git add AppLauncher.qml ControlCenter.qml NotificationCenter.qml
git commit -m "feat(panels): blur large surfaces and theme notification center"
```

---

### Task 5: Blur behind menus, popups, OSD and notifications

**Files:**
- Modify: `PowerMenu.qml` (`panel`), `ThemeMenu.qml` (`menuBox`), `ClipboardMenu.qml` (`clipboardBox`), `CalendarPopup.qml` (`calendarBox`), `WeatherPopup.qml` (`popupBox`), `Osd.qml` (`pill`), `AudioPopup.qml` (`card`, add import), `NetworkPopup.qml` (`card`, add import), `PlayerPopup.qml` (`playerCard`, add import), `NotificationPopup.qml` (`popupColumn`, radius 12)

**Interfaces:**
- Consumes: the Task 3 `BackgroundEffect.blurRegion` pattern; every file's root id is `root`. `AudioPopup`, `NetworkPopup` and `PlayerPopup` are `PopupWindow`, not `PanelWindow`; the attached type works through `WindowInterface`, but those three files need `import Quickshell.Wayland` added.
- Produces: ten gated blur regions; no new files.

- [ ] **Step 1: Attach one gated region per window**

Seven files already import `Quickshell.Wayland`; add that import to `AudioPopup.qml`, `NetworkPopup.qml` and `PlayerPopup.qml`. Then add `BackgroundEffect.blurRegion: Region { Region { item: root.visible && Theme.glassEnabled && Theme.glassBlur ? <surfaceId> : null; radius: <surfaceRadius> } }`. Read each file's `radius` from its existing `GlassSurface`; do not change it. For `NotificationPopup.qml`, use `popupColumn` with a literal `radius: 12` because delegates are dynamic.

- [ ] **Step 2: Verify**

```bash
qmllint PowerMenu.qml ThemeMenu.qml ClipboardMenu.qml CalendarPopup.qml WeatherPopup.qml Osd.qml AudioPopup.qml NetworkPopup.qml PlayerPopup.qml NotificationPopup.qml > /tmp/opencode/refine-task5-lint.txt 2>&1
grep -c 'Error:' /tmp/opencode/refine-task5-lint.txt
```

Expected: 0 errors; no new warning classes.

- [ ] **Step 3: Commit**

```bash
git add PowerMenu.qml ThemeMenu.qml ClipboardMenu.qml CalendarPopup.qml WeatherPopup.qml Osd.qml AudioPopup.qml NetworkPopup.qml PlayerPopup.qml NotificationPopup.qml
git commit -m "feat(popups): add gated backdrop blur regions"
```

---

### Task 6: Runtime blur flag and final verification

**Files:**
- Modify (outside repo, with backup): `${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ui-style.json`

**Interfaces:**
- Consumes: all produced tokens and gated regions from Tasks 1-5.
- Produces: runtime config with `glassBlur: true`, all other explicit values byte-preserved; verification logs in `/tmp/opencode/`.

- [ ] **Step 1: Back up and flip only `glassBlur`**

```bash
cp "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ui-style.json" "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/ui-style.json.bak-refine"
python3 - <<'PY'
import json
import os
from pathlib import Path
p = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "quickshell" / "ui-style.json"
with open(p) as f: d = json.load(f)
d["glassBlur"] = True
with open(p, "w") as f: json.dump(d, f, separators=(",", ":"))
PY
```

Expected: backup exists; re-read shows `glassBlur is True` and every other key unchanged from the backup.

- [ ] **Step 2: Full lint**

```bash
find . -path ./.git -prune -o -name '*.qml' -print0 | xargs -0 qmllint > /tmp/opencode/refine-final-lint.txt 2>&1; echo "EXIT=$?"
grep -c 'Error:' /tmp/opencode/refine-final-lint.txt
```

Expected: exit 0, 0 `Error:`. Warning count must not exceed the 956 baseline; new warnings must be justified or removed.

- [ ] **Step 3: Isolated IPC smoke**

Start a separate Quickshell instance with a temporary config in an isolated Wayland session. For each of `launcher`, `controlcenter`, `clipboard`, `thememenu` and `powermenu`, call its toggle via IPC; check the process is alive before and after the call, the IPC exit status is zero and there are no new stderr lines.

- [ ] **Step 4: Config-variant smoke**

Repeat startup with temp configs: `glassEnabled:false`, `glassBlur:false`, `sheenEnabled:false`, `glassPreset:""`. Expected: all start, no new errors, explicit values remain in the temp JSON after shutdown.

- [ ] **Step 5: Commit**

No source changes expected; only record the verification result. If a fix was required, commit it with `fix(refine): ...`.

- [ ] **Step 6: Hand off for visual confirmation**

Ask the user to reload Quickshell and compare with the mockup. Headless checks cannot confirm appearance.
