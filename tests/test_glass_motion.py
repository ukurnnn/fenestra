"""Opt-in native GlassSurface motion regression using a disposable X11 RHI.

No compositor refraction or hardware performance is inferred from this fixture.
It tests the actual production QML and shader pack against software OpenGL, with
no access to the user's display, configuration or compositor.
"""
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import tempfile
import unittest

from qml_fixture import niri_fixture, stage_fixture

SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_GLASS_MOTION") == "1",
                     "opt-in: requires qs, xvfb-run, Xvfb, xauth, dbus-run-session and Mesa OpenGL")
class GlassMotionTests(unittest.TestCase):
    def test_shader_sweep_lifecycle_no_idle_repaints(self):
        for command in ("qs", "xvfb-run", "Xvfb", "xauth", "dbus-run-session"):
            self.assertIsNotNone(shutil.which(command), f"missing dependency: {command}")
        with tempfile.TemporaryDirectory(prefix="fenestra-glass-motion-") as tmp:
            home = Path(tmp)
            shell = shutil.copytree(SHELL, home / ".config/quickshell")
            runtime = home / "run"
            runtime.mkdir(mode=0o700)
            style = json.loads((shell / "ui-style.default.json").read_text())
            style.update(uiStyle="glass", motionProfile="standard", motionSpeed=1, sheenEnabled=True)
            (shell / "ui-style.json").write_text(json.dumps(style))
            script = stage_fixture(shell, "glass-motion.qml")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(home / ".config"),
                       XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                       XDG_DATA_HOME=str(home / ".local/share"), XDG_RUNTIME_DIR=str(runtime),
                       QT_QPA_PLATFORM="xcb", QT_QUICK_BACKEND="rhi", QSG_RHI_BACKEND="opengl",
                       LIBGL_ALWAYS_SOFTWARE="1", QSG_INFO="1", FENESTRA_NO_AUTOMATION="1",
                       FENESTRA_NO_SHELL_UPDATE_CHECK="1", QS_DISABLE_CRASH_HANDLER="1",
                       DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus")
            for key in ("WAYLAND_DISPLAY", "DISPLAY", "XAUTHORITY", "NIRI_SOCKET",
                        "DBUS_SESSION_BUS_ADDRESS", "HYPRLAND_INSTANCE_SIGNATURE",
                        "QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)
            niri_fixture(env, home)
            # Own a disposable process group so a fixture timeout cannot
            # leave Xvfb or Quickshell running on the CI worker.
            proc = subprocess.Popen(
                ["dbus-run-session", "--", "xvfb-run", "--auto-servernum",
                 "--error-file=/dev/stderr",
                 "--server-args=-screen 0 1024x768x24 +extension GLX -nolisten tcp",
                 "qs", "-p", str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, text=True, start_new_session=True)
            try:
                output, _ = proc.communicate(timeout=38)
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGTERM)
                try:
                    output, _ = proc.communicate(timeout=3)
                except subprocess.TimeoutExpired:
                    os.killpg(proc.pid, signal.SIGKILL)
                    output, _ = proc.communicate()
                self.fail(f"Glass motion fixture timed out\n{output}")
            self.assertEqual(proc.returncode, 0, output)
            self.assertNotRegex(output, r"GLASS_MOTION_FAILURE|TypeError|ReferenceError|Binding loop detected")
            self.assertRegex(output, r"(?i)(llvmpipe|softpipe|swrast|software rasterizer)", output)
            match = re.search(r"GLASS_MOTION_OK (\{.*\})", output)
            self.assertIsNotNone(match, output)
            observations = json.loads(match[1])
            self.assertGreater(observations["slowOpeningMs"], 1.65 * observations["fastOpeningMs"])
            for state in ("slowSettled", "fastSettled", "resizeSettled", "hiddenMidSweep",
                          "reducedMidSweep", "reducedReopen", "masterOffReopen"):
                self.assertEqual(observations[state]["sweepUpdates"], 0, state)
                self.assertLessEqual(observations[state]["submissions"], 2, state)
            print("Glass motion observations:", json.dumps(observations, sort_keys=True))
