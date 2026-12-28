"""First GUI upgrade from the shipped v0.4.1 archive to the local HEAD.

Opt in on a disposable headless Sway session with a private D-Bus. The old
settings importer, UI, revision checker and detached apply worker run from
the archive. Only the read-only API responses and Git origin are local.
"""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import tempfile
import time
import unittest

from test_bar_edges_ipc import until

REPO = Path(__file__).resolve().parents[1]
OLD = "34ac7080b6a07977a6caa22e909494273655114e"

# Run the installed checker with the same JSON inputs it would receive from
# GitHub. Do not edit the installed tree, even to add test instrumentation.
FEED = """import json, os, runpy, sys
checker = runpy.run_path(sys.argv[1])
tip = dict(sha=os.environ["CANDIDATE"], commit=dict(message="Fenestra upgrade fixture"))
def get(path):
    if path.startswith("/commits?"): return [tip]
    if path.startswith("/compare/"):
        return dict(status="ahead", ahead_by=1, behind_by=0, commits=[tip])
    if path == "/releases/latest": return dict(tag_name="v0.4.1", draft=False, prerelease=False)
    if path == "/commits/v0.4.1": return dict(sha=os.environ["LEGACY"], commit=dict(message="0.4.1"))
    raise ValueError(path)
print(json.dumps(checker["check_with_release"](checker["SHELL"], get)))
"""

PYTHON = """#!/bin/sh
case "$2" in
    */tools/shell_updates.py) exec "$REAL_PYTHON" -B "$HOME/feed.py" "$2" ;;
    */tools/in_shell_update.py)
        if [ "$3" = apply ]; then sha256sum "$2" > "$HOME/apply.sha"; fi ;;
esac
exec "$REAL_PYTHON" "$@"
"""


@unittest.skipUnless(os.getenv("FENESTRA_TEST_LEGACY_GUI") == "1" and os.getenv("FENESTRA_TEST_IPC") == "1",
                     "opt in with private headless Sway and full Git history")
class LegacyGuiTests(unittest.TestCase):
    def test_first_upgrade_keeps_real_import_snapshots(self):
        run = Path(os.environ["XDG_RUNTIME_DIR"]).resolve()
        login = Path(f"/run/user/{os.getuid()}")
        bus = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
        self.assertTrue(run != login and bus and str(login) not in bus)
        for key in ("SWAYSOCK", "WAYLAND_DISPLAY"):
            socket = (run / os.environ[key]).resolve()
            self.assertTrue(socket.parent == run and socket.is_socket())
        outputs = json.loads(sp.check_output(["swaymsg", "-r", "-t", "get_outputs"], timeout=4))
        self.assertTrue(outputs and all(o["name"].startswith("HEADLESS-") for o in outputs))
        self.assertFalse(os.environ.get("NIRI_SOCKET") or os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"))
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / "config"
            config.mkdir()
            target = config / "quickshell"
            # Keep every writable Git ref inside the disposable mirror, even
            # if the test runner inherited a worktree or hook environment.
            clean = {k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
            def git(*args, cwd=REPO):
                return sp.check_output(["git", *args], cwd=cwd, env=clean, timeout=30)

            new = git("rev-parse", "HEAD").decode().strip()
            git("merge-base", "--is-ancestor", OLD, new)
            git("clone", "-q", "--bare", "--shared", str(REPO), "mirror", cwd=home)
            git("update-ref", "refs/heads/master", new, cwd=home / "mirror")
            archive = git("archive", OLD, "shell")
            sp.run(["tar", "-xf", "-"], cwd=config, input=archive, check=True)
            (config / "shell").rename(target)
            revision = target / ".fenestra-revision"
            self.assertEqual(revision.read_text().strip(), OLD)
            worker = hashlib.sha256((target / "tools/in_shell_update.py").read_bytes()).hexdigest()

            tools = home / "bin"
            tools.mkdir()
            (home / "feed.py").write_text(FEED)
            (tools / "python3").write_text(PYTHON)
            (tools / "git").write_text(
                '#!/bin/sh\nexec "$REAL_GIT" -c "url.$HOME/mirror.insteadOf=https://github.com/ukurnnn/fenestra.git" "$@"\n')
            for name in ("python3", "git"):
                (tools / name).chmod(0o700)
            for name in ("curl", "checkupdates", "pacman", "cliphist", "nmcli", "bluetoothctl",
                         "powerprofilesctl", "wpctl", "pactl", "playerctl", "notify-send"):
                (tools / name).symlink_to("/bin/false")
            env = dict(clean, HOME=tmp, XDG_CONFIG_HOME=str(config), XDG_STATE_HOME=str(home / "state"),
                       XDG_CACHE_HOME=str(home / "cache"), XDG_DATA_HOME=str(home / "data"),
                       PIPEWIRE_RUNTIME_DIR=str(home / "no-pipewire"), PULSE_SERVER=f"unix:{home}/no-pulse",
                       DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-bus", GIT_ALLOW_PROTOCOL="file",
                       PATH=str(tools) + os.pathsep + os.environ["PATH"], REAL_PYTHON=shutil.which("python3"),
                       REAL_GIT=shutil.which("git"), LEGACY=OLD, CANDIDATE=new, QS_DISABLE_CRASH_HANDLER="1")
            for key in ("FENESTRA_NO_SHELL_UPDATE_CHECK", "QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)

            def invoke(*args, check=True):
                return sp.run(args, cwd=home, env=env, capture_output=True, text=True, timeout=6, check=check).stdout.strip()

            files = {"widget-config.json": dict(clockPosition="custom", clockX=.377, clockY=.122, gridSize=48),
                     "dock-config.json": dict(position="right", enabled=False, iconSize=44, pinnedApps=["kitty.desktop"]),
                     "bar-config.json": dict(position="bottom", style="full")}
            originals = {}
            for name in files:
                originals[name] = (target / name.replace(".json", ".default.json")).read_bytes()
                (target / name).write_bytes(originals[name])
            backup = home / "import.json"
            backup.write_text(json.dumps(dict(app="fenestra", version=1, files=files)))
            invoke("python3", "-B", target / "tools/settings-backup.py", "import", backup, target, target)
            snapshot, = target.glob(".before-import-*")
            for name, data in originals.items():
                self.assertEqual((snapshot / name).read_bytes(), data)

            record = home / "state/fenestra/shell-update.json"
            def restored():
                return record.exists() and json.loads(record.read_text()).get("recovery", {}).get("importsRestored")

            def page():
                return invoke("qs", "ipc", "-p", target, "call", "controlcenter", "current", check=False)

            def frame(name):
                out = os.getenv("FENESTRA_TEST_LEGACY_FRAMES")
                if out:
                    invoke("grim", Path(out).resolve() / f"{name}.png")

            with sp.Popen(["wtype", "-s", "90000"], cwd=home, env=env) as seat, \
                    (home / "log").open("w") as log, \
                    sp.Popen(["qs", "-p", target], cwd=home, env=env, stdout=log, stderr=log) as old:
                try:
                    until(page, bool, "old shell IPC")
                    invoke("qs", "ipc", "-p", target, "call", "controlcenter", "open", "shellupdates")
                    until(page, lambda p: p == "shellupdates", "old GUI")
                    invoke("wtype", "-s", "1100", "-k", "Right", "-s", "160", "-k", "Down",
                           "-s", "160", "-k", "Return", "-s", "400")
                    self.assertFalse((home / "apply.sha").exists())
                    frame("confirmation")
                    invoke("wtype", "-k", "Return")
                    until(restored, bool, "old worker and restarted shell recovery", timeout=40)
                    self.assertIsNotNone(old.poll())
                    until(page, lambda p: p == "shellupdates", "reopened settings")
                    time.sleep(.4)
                    frame("restarted")
                    self.assertEqual((home / "apply.sha").read_text().split()[0], worker)
                    self.assertEqual(revision.read_text().strip(), new)
                    state = json.loads(record.read_text())
                    self.assertEqual(state["phase"], "done")
                    slot = config / state["recovery"]["name"] / "quickshell"
                    self.assertEqual((slot / ".fenestra-revision").read_text().strip(), OLD)
                    for name, settings in files.items():
                        current = json.loads((target / name).read_text())
                        self.assertEqual({key: current[key] for key in settings}, settings)
                        for location in (target, slot):
                            self.assertEqual((location / snapshot.name / name).read_bytes(), originals[name])
                finally:
                    seat.terminate()
                    if old.poll() is None:
                        old.terminate()
                    invoke("qs", "kill", "-p", target, check=False)
