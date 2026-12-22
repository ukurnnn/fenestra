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
