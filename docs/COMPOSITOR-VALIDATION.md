# Compositor portability: runtime checks

Tested Fenestra `893d1ec2c1fe6a62dc4c762f3d82a02f1fc3f6d2` on **Hyprland 0.57.2** (Arch package 0.57.2-5) and **Niri 26.04** with Quickshell 0.3.2 and Qt 6.12.1. Both were real, private Wayland displays with separate home, runtime and D-Bus directories. The two applications, their icons and their titles were test data.

| Check | Result on both compositors |
|---|---|
| Detect active session | Fenestra connected to the expected compositor and read its actual output, workspaces and windows. |
| Launcher | With two windows on different workspaces, typing `#Quartz Notes` and pressing Enter focused that window across workspaces. |
| Workspace Overview | Searching by title and confirming a move with Ctrl+M, Enter moved the window. The destination was independently checked with `hyprctl -j clients` or `niri msg -j windows`. |
| Bar and dock | The bar and enabled dock mapped at all four edges across Material UI, Classic and Glass; the dock saw the running app. |
| Control Center and capture | The Bar page opened and the Fenestra `screenshot captureScreen` IPC saved a complete PNG from the selected output. |
| Optional greeter | The same greeter QML opened under each login-screen host; ending the greeter closed the private compositor cleanly. Real credentials, an actual login, and power actions were **not** tested. |

Hyprland also loaded the [optional Lua integration](../integrations/hyprland/fenestra.lua) both as a standalone config and via `require("fenestra")`, with no runtime config errors and all five shortcuts registered.

## Hyprland, 1920 × 1080

These gallery frames were refreshed on shell `ef02ea6d363a084c486e8595be9f319b927d084e`, separately from the validation run above. They show the full private output with a public-domain painting, two test applications and an original track playing through a silent MPRIS player. [Capture details and artwork](screenshots/README.md).

[![Control Center showing the Bar settings on Hyprland](screenshots/portability/hyprland-control-center.webp)](screenshots/portability/hyprland-control-center.webp)

[![Workspace Overview with two live sample applications on separate Hyprland workspaces](screenshots/portability/hyprland-workspace-overview.webp)](screenshots/portability/hyprland-workspace-overview.webp)

The tests used nested compositors on a headless output, with only a GPU render node exposed. These checks do not certify physical outputs or hotplug, a hardware keyboard, system services, login/PAM, performance, or refraction of other windows on Hyprland. See [compositor setup and feature limits](COMPOSITORS.md).
