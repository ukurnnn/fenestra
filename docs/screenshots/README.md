# About the screenshots

## Fenestra 0.5.0 gallery

The [new gallery](../../README.md#-gallery) contains real full-output screenshots captured from master `e9e3c22f96ddbd620a2d37371f0f3a80850b9916` (Fenestra 0.5.0 candidate), with the Greeter and Lock Screen frames captured from its included commit `2bc38f34bb1d5f945b0e73700b8f237859f74fab`. The desktop hero frame used a private headless Sway 1.12 output; Settings, Launcher and Wallpaper Studio ran in a nested Niri 26.04 session within a separate headless Sway output (1920×1080 at scale 1). The Greeter and Lock Screen use real isolated Sway test frames at 1280×720 and 1600×900, scales 1 and 1.25, with test account and indicator data. No production login or unlock was performed.

The screenshots are encoded WebP at their original dimensions without added UI elements, retouching or compositing. Each test session has an isolated home, runtime and D-Bus; the background uses the public-domain paintings listed below, and the palette comes from Matugen. Visible resource readings are the capture-time readings, not performance benchmarks. The gallery does not claim optional native optical refraction verification. The system desktop, user wallpaper and production configuration were not changed.

## Earlier showcase

| [Desktop](showcase/fenestra-desktop.webp) | [Player](showcase/fenestra-player.webp) | [Calendar](showcase/fenestra-calendar.webp) | [Notifications](showcase/fenestra-notifications.webp) |
| --- | --- | --- | --- |
| [Left bar](showcase/fenestra-bar-left.webp) | [Bottom bar](showcase/fenestra-bar-bottom.webp) | [Right bar](showcase/fenestra-bar-right.webp) | [Monitor profiles](showcase/fenestra-monitor-profiles.webp) |
| [Automation](showcase/fenestra-automation.webp) | [Extension widgets](showcase/fenestra-extension-widgets.webp) | [Glass](showcase/fenestra-glass.webp) | [Material](showcase/fenestra-material.webp) |

The earlier showcase contains full 1920 × 1080 captures of Fenestra on Niri 26.04, with the [Hyprland pair](../COMPOSITOR-VALIDATION.md#hyprland-1920--1080) captured separately on Hyprland 0.57.2. Eighteen frames were captured from shell `ef02ea6d363a084c486e8595be9f319b927d084e` (revised popups, desktop widgets and side-rail layout). The [expanded player](showcase/fenestra-player.webp) was recaptured from `a89e920e86ed9c8c7afc28c63b72c152c7ddf69e` after its transport layout changed. The screenshots illustrate these revisions of the shell, not a reconstruction of a tagged release.

- Each frame is the whole output at scale 1, captured with `grim` and encoded as WebP without resizing. No panel or widget was composited into an image. No optional live-window refraction rules were configured.
- Both compositors ran on an isolated headless display with their own runtime, session bus and temporary home. The example apps, notifications, weather and hardware readings are demo data. The Hyprland Overview lists two real test windows in different workspaces.
- The dark and light palettes were generated from the two wallpapers using Fenestra’s Matugen integration. The gallery does not install these wallpapers or change anyone’s personal settings.
- Both the bar and desktop clock were set to minutes. Elapsed and remaining times inside the media controls are playback counters, not clocks.
- **Low Tide** is an original 2:54 instrumental rendered for the gallery without third-party samples or recordings. A private MPRIS player decoded the track into a synchronized null audio sink. Its playback state and advancing position were checked for every frame. The audio itself is not part of the shell installation.

## Artwork

The desktop backgrounds are reproductions of two paintings designated public domain by Wikimedia Commons. The player thumbnail uses a detail from the winter painting.

- Frederic Edwin Church, [*Home by the Lake* (1852)](https://commons.wikimedia.org/wiki/File:Frederic_Edwin_Church_-_Home_by_the_Lake_(1852).jpg), Crystal Bridges Museum of American Art.
- Gustaf Fjæstad, [*Sun Reflections on a Winter Landscape* (1917)](https://commons.wikimedia.org/wiki/File:Gustaf_Fj%C3%A6stad_-_Sun_reflections_on_a_winter_landscape_1917.jpg).

The `polish/` frames are historical [release-test evidence](../POLISH-VALIDATION.md#integrated-release-check), not part of this showcase. They intentionally remain paired with their tested commit and original matrix results.
