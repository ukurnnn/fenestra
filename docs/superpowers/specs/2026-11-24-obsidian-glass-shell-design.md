# Obsidian Glass Shell — design

Date: 2026-11-24

## Intent

The user is satisfied with shell speed and wants a deliberately premium visual direction: dark translucent "liquid glass" in the spirit of Apple, chosen from three mockups as **B · Тёмный обсидиан**. The shell should look like one coherent system: bar islands, launcher, control center, popups and OSD share the same layered glass recipe.

## Goals

- Establish an **obsidian glass** house style: dark tinted base, thin accent rim, soft top glow, restrained inner reflection, deep but not black-shadowed elevation.
- Put the effect behind **one shared QML component** and **Theme-owned tokens**, so surfaces do not each invent their own glass.
- Keep all existing theme presets and glass knobs usable; make obsidian the default look while leaving light/strong/balanced selectable.
- Preserve current performance: no **new** per-frame animation beyond the existing control-center and player sheens; no heavy shader or compositor-dependent requirement.
- Preserve current geometry, IPC, launcher ranking, and control-center behavior.

## Non-goals / anti-goals

- Do not change launcher ranking, frecency, file search, IPC targets, Niri integration, or control-center page logic.
- Do not rewrite the control-center split into a monolith or restructure `shell.qml` beyond the surfaces being wrapped.
- Do not fix unrelated known issues in this project (`ThemeMenu` calling no-op `Theme.setTheme`, orphan QML files, `AudioPopup.streamNodes` warnings).
- Do not make text harder to read or introduce large blurred regions that cost frames.
- Do not require the compositor to provide real backdrop blur; `glassBlur` remains an optional visual boost only.

## Constraints

- Quickshell QML rules from the `quickshell-qml` skill apply: root-level functions/ids, `required property var modelData` in delegates, `Layout.*` inside layouts, `FileView` `preload: true` where startup data is needed, and `qs -p` smoke checks after edits.
- `Theme.qml` is a singleton; it already owns palette, glass colors, `ui-style.json` load/save, and `glassPreset`. New visual tokens belong there, not in individual windows.
- Existing UI style schema is version 2 (`ui-style.default.json`, `Theme.qml:151-176`). The design may reuse the existing `glassPreset` string and existing numeric knobs; no new persisted field is required.
- Bar islands deliberately removed `Behavior on color`/`border.color` to avoid glass-mode flicker (`shell.qml:138,175`). The shared component must not reintroduce color animations by default.

## Approaches considered

1. **Theme tokens only** — add obsidian colors to `Theme.qml` and update each existing `Rectangle` inline. Smallest diff, but the layered recipe would be duplicated across ten surfaces and drift over time. Rejected.
2. **Theme tokens + shared `GlassSurface.qml` (chosen)** — add derived tokens in `Theme.qml`, create one reusable layered component, and use it for major surfaces. One place to tune, consistent look, still compatible with existing knobs. Slightly larger diff and requires checking each surface's geometry.
3. **Inline per-file polish** — fastest locally, but highest inconsistency risk. Rejected because the user explicitly wants an Apple-level coherent look.

## Decision

Use approach 2. Add obsidian tokens and a `GlassSurface.qml` component; migrate surfaces in phases; keep existing knobs and presets.

## Parts of the how already decided

### Visual reference (the approved mockup B)

The chosen screen used these concrete colors; they are the target the tokens must reproduce:

- backdrop gradient: `#101820` → `#1b2d3a` → `#33454f` with a cyan radial glow at the top right,
- dark glass base: `rgba(12,20,28,0.60)` for the bar, `rgba(10,18,26,0.68)` for the launcher card,
- accent rim: `rgba(140,210,235,0.35)` (cyan-family, derived from the theme accent),
- text: `#d8eef5`,
- effect: `backdrop-filter: blur(18-24px)`, thin light rim, deep soft shadow, no colored fill.

`Theme` must derive these from the active Matugen accent rather than hardcoding `#8cd2eb`, so changing the wallpaper palette moves the rim and glow with it.

### Theme and persisted style

- Extend `applyGlassPreset(id)` (`Theme.qml:250-261`) with an exact `obsidian` recipe using the existing knobs: `{ opacity: 0.86, tint: 1.45, highlight: 1.15, border: 1.35 }`. This is intentionally between `balanced` and `strong`: darker and more saturated than balanced, less harsh than strong.
- Change `ui-style.default.json` `glassPreset` to `"obsidian"`.
- Preset migration: only a **missing** `glassPreset` key in an existing runtime config is upgraded to `"obsidian"`. Every explicit value is preserved — including `"balanced"` (the "Сбаланс." button keeps working) and `""` (custom slider state, set by the four GlassSlider handlers). On this machine `ui-style.json` currently has `glassEnabled: false` and `glassPreset: "light"`, so it is set explicitly to `obsidian` + `glassEnabled: true` with a backup before testing.
- Add derived readonly properties in `Theme.qml`:
  - `glassEdge`: `mix(accent, accent2, 0.35)` with alpha `min(0.75, 0.42 * glassBorderStrength * glassOpacity)`.
  - `glassInnerGlow`: `mix(white, accent, 0.72)` with alpha `min(0.55, 0.22 * glassHighlightStrength)`.
  - `glassDepthShadow`: `Qt.rgba(0, 0, 0, min(0.5, 0.34 * glassOpacity))`.
  - `glassPanelSoft`: `mix(surface, accent, 0.24 * _tint)` with `glassAlpha(0.24)`; this also resolves the currently referenced-but-undefined `Theme.glassPanelSoft` in `PowerMenu.qml:93`.
- Keep `glassEnabled === false` returning flat, opaque-ish surfaces derived from `bg`/`surface`, not invisible panels.

### Shared component

Create `GlassSurface.qml` as an `Item` with a `default property alias` for children. Public API:

- `base` (color, default `Theme.glassPanel`)
- `edge` (color, default `Theme.glassEdge`)
- `innerGlow` (color, default `Theme.glassInnerGlow`)
- `radius` (real, default `20`)
- `borderWidth` (int, default `1`)
- `elevated` (bool, default `true`) — enables soft drop shadow behind the base
- `highlight` (bool, default `true`) — enables top gradient
- `sheen` (bool, default `false`) — enables the slow diagonal sheen; available to any caller (control-center panel and PlayerPopup), not hardcoded to one surface
- `sheenActive` (bool, default `true`) — gates the sheen animation to the caller's visibility, so a hidden control center or player does not animate off-screen
- `sheenDuration` (int, default `8000`), `sheenPause` (int, default `4500`), `sheenOpacity` (real, default `0.55`) — preserve the control-center timing; PlayerPopup overrides them with `6500`, `3200`, `0.7`
- `animateColor` (bool, default `false`) — opt in only where the caller already has `Behavior on color`/`border.color` fades; bar islands stay false

Internal layers, in z order:
1. shadow/elevation rectangle,
2. base rectangle with `radius`, `base`, `edge`, `borderWidth`,
3. top highlight gradient using `innerGlow`,
4. optional clipped sheen item,
5. default child content item.

The component must not assume a `Layout` parent; callers keep their own anchors/geometries.

### Surfaces to migrate

Scope is the **active runtime shell only**. Orphan/unreferenced files (`NotificationCenter.qml`, `ThemeSwitcher.qml`) and unrelated sub-project shells (greeter/SDD scratch) are out of scope. Any other `Theme.glass*` consumer not enumerated below — notably CC page/card backgrounds — inherits the new tokens automatically through `Theme`, so it needs no per-file migration. Mixed old/new glass is acceptable only for those token-driven inners; top-level surfaces must all use `GlassSurface`.

Phase 1 — core:
- `shell.qml`: `monoBarBg` and all **nine** island backgrounds; preserve all existing `Behavior` blocks and `moduleId` properties.
- `AppLauncher.qml`: launcher box and search/results container; for ListView delegates use simple token-driven `Rectangle`s rather than full `GlassSurface` to avoid stacking three layers per row.
- `ControlCenter.qml`: main `panel`; move `panelSheen` behavior into `GlassSurface` with `sheen: true`; preserve the `z: 3` header fix and drag area.

Phase 2 — popups/menus:
- `AudioPopup.qml`, `NetworkPopup.qml`, `PlayerPopup.qml`, `CalendarPopup.qml`, `WeatherPopup.qml`, `ClipboardMenu.qml`, `ThemeMenu.qml`, `PowerMenu.qml`, `Osd.qml`, `NotificationPopup.qml` background cards.
- For urgency-colored borders (`NotificationPopup`, `PlayerPopup`) keep callers overriding `edge`.
- Where a caller already animates color changes, set `animateColor: true` to keep its fade; where it does not, leave the default false. Never add a fade to the islands.
- Keep `PlayerPopup`'s existing sheen animation; use the generalized `sheen` API rather than removing visible behavior.

Phase 3 — settings visibility:
- Add an "Obsidian" choice in `controlcenter/CCColorsPage.qml` glass preset controls only. Do **not** change `ThemeMenu.qml` geometry or add a preset row there: it has no preset controls, and its existing theme buttons are known no-ops explicitly out of scope.

## Left to the implementer

- Use `qmllint` on every touched QML file and on the full QML set.
- Smoke-test with a temporary `qs -p` copy; verify no new errors beyond the known `AudioPopup.qml streamNodes` and notification-registration warnings.
- Verify via IPC that `launcher`, `controlcenter`, and popup toggles still work and that launcher width remains `600` when visible.
- Verify `glassEnabled: false` and `sheenEnabled: false` still produce usable flat surfaces.
- Back up `~/.config/quickshell/ui-style.json` before migration testing and restore it afterward.
- Ask the user to visually confirm the final look; the agent can prove "no new errors", not "looks premium".
