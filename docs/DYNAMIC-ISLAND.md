# Dynamic Island activities

In Control Center → Bar, choose **Dynamic Island**. Active status chips use the existing services directly and do not start extra polling:

| Chip | When it appears | What clicking it does |
|---|---|---|
| Recording | Fenestra is recording the screen, even if the Power module is hidden | Stops the current recording so the existing save flow can finish |
| ↑ Updates | Packages are waiting and the separate Updates module is not visible | Opens Control Center → Updates. It never installs anything |
| Do Not Disturb | Manual or scheduled Do Not Disturb is active | Opens Control Center → Notifications without changing DND |

The music module, clock alignment and other bar layouts stay unchanged. These chips do not show downloads, third-party recordings or application/device events that Fenestra does not track. Labels support Russian and English.

Run the production-shell fixture in a disposable Wayland session with `FENESTRA_TEST_IPC=1 python3 -m unittest discover -s tests -p test_island_ipc.py -v`. The fixture injects mock activity state into an isolated copy, and does not record pixels, stop a real recording or run a package manager.
