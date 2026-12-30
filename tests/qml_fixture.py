"""Stage a QML entry point beside the isolated shell it exercises."""
import os
from pathlib import Path


def stage_fixture(shell, name, source_root="../shell"):
    # qmllint resolves the source-tree imports. Quickshell's directory scanner
    # needs the imported files inside the temporary configuration root.
    source = Path(__file__).with_name(name).read_text()
    script = shell / name
    script.write_text(source.replace(f'import "{source_root}', 'import ".'))
    return script


def with_desktop_probes(source):
    """Expose the legacy single-output probes in a disposable shell copy.

    A second IpcHandler injected into the same copy reuses the bindings.
    Keep them live so a change of output also changes which panel is inspected.
    """
    if "readonly property var qaBarDesktop:" in source:
        return source
    root, desktop = "    id: rootShell\n", "        id: desktop\n"
    if source.count(root) != 1 or source.count(desktop) != 1:
        raise AssertionError("Expected one ShellRoot and one Desktop component")
    bindings = """
    readonly property var qaBarDesktop: desktopFor(BarConfig.placement.screen)
    readonly property var mainPanel: qaBarDesktop?.panel
    readonly property var dock: desktopFor(DockConfig.placement.screen)?.launcherDock
    readonly property var clockPanel: desktopFor(MonitorLayouts.primary)?.clockWidget
    readonly property var statsPanel: desktopFor(MonitorLayouts.primary)?.statsWidget
"""
    # These IDs are now local to each Desktop delegate. Aliases do not
    # instantiate any extra bar modules or compete with the shell's services.
    aliases = ""
    for item in ("sideRailLoader", "overflowBackground", "overflowFlick", "dynamicBar",
                 "dynamicActivities", "wsIsland", "wsRepeater", "mprisContent", "cavaRow",
                 "centerIsland", "clock", "clockText", "weatherModule", "netIsland", "netRow",
                 "layoutIsland", "sysIsland", "volIsland", "volRow"):
        aliases += f"        readonly property alias qa_{item}: {item}\n"
        bindings += f"    readonly property var {item}: qaBarDesktop?.qa_{item}\n"
    return source.replace(desktop, desktop + aliases).replace(root, root + bindings)


def niri_fixture(env, home=None):
    """Select the synthetic Niri stream, never an inherited Hyprland instance.

    A test that already supplies a fake socket/CLI can just pass its env. For
    tests injecting state directly into the Niri adapter, fabricate an idle
    stream instead; it does not contact the parent desktop or overwrite state.
    """
    env["XDG_CURRENT_DESKTOP"] = "niri"
    env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
    if home is not None:
        home = Path(home)
        commands = home / "fixture-niri-bin"
        commands.mkdir(exist_ok=True)
        cmd = commands / "niri"
        cmd.write_text("#!/bin/sh\ncase \"$*\" in\n"
                       "  'msg --json event-stream') exec /bin/sleep 120;;\n  *) exit 1;;\nesac\n")
        cmd.chmod(0o700)
        env["PATH"] = str(commands) + os.pathsep + env.get("PATH", os.defpath)
        env["NIRI_SOCKET"] = str(home / "fixture-niri.sock")
    return env
