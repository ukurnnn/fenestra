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

## Output changes and shell restart

The Fenestra 0.3.0 baseline could save a widget move or resize in the wrong place if its screen changed coordinates while the pointer was held. The fix cancels only the outstanding edit; the saved position and size stay unchanged. These checks used private compositor sessions, a fresh `./install.sh --copy` and the normal `qs` entry point:

| Session | Checked |
| --- | --- |
| **Niri 26.04**, one nested Winit output | Changing the compositor scale from 1 to 1.5 changed a 1920 × 1080 output to 1280 × 720 logical pixels. Pausing and resuming **only the test shell process** during reconfiguration discarded the stale edit. `qs kill --pid` followed by `qs` brought back the configured bar, dock and working Control Center. |
| **Hyprland 0.57.2**, one nested output plus a virtual `headless` output | The bar was on the 150% display, the dock on the 100% display. Removing the bar's output closed its open calendar and moved the bar to the dock's output. Recreating the same connector restored the bar's own edge without reopening the calendar. A separate scale change during a paused widget gesture left the saved file byte-for-byte unchanged. Restart preserved both output selections. |
| **Sway, two headless outputs** | `tests/test_monitor_placement_ipc.py` checks physical layer pixels, popup routing and unplug/return. Qt Quick pointer events drag and resize the actual widgets across a logical size change and between two modes at the same 960 × 720 logical size. In the latter, window DPR changed from 1.25 to 1.5 (or back) while screen DPR stayed 2; a late release must not save the interrupted edit. |

These are **not** tests of physical monitor hotplug, hardware suspend/resume, or DPMS. Nested Niri exposed one connector, so two-output removal/return was tested under Hyprland and Sway. For fractional scale, check the compositor (`niri msg -j outputs` or `hyprctl -j monitors`): in these runs Qt reported a screen DPR of 2 even when the compositor was configured at 1.5.
