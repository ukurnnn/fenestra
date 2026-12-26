"""Integration test for the exact commands used by Niri, on a private display."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
import unittest


SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class OverlayIpcTests(unittest.TestCase):
    def test_shortcuts(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(SHELL, config / "quickshell")
            style = json.loads((shell / "ui-style.default.json").read_text())
            style.update(uiStyle="glass", glassSilk=True)
            (shell / "ui-style.json").write_text(json.dumps(style))
            # Never request weather or clipboard history during this test.
            tools = home / "bin"
            tools.mkdir()
            for name in ("curl", "cliphist"):
                (tools / name).symlink_to("/bin/false")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config),
                       XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                       XDG_DATA_HOME=str(home / ".local/share"),
                       PATH=str(tools) + os.pathsep + os.environ["PATH"], NO_COLOR="1", FENESTRA_NO_SHELL_UPDATE_CHECK="1")
            for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)

            def call(*args, check=True):
                result = subprocess.run(["qs", "ipc", "call", *args], env=env, cwd=home,
                                        capture_output=True, text=True, timeout=5)
                if check:
                    self.assertEqual(result.returncode, 0, (args, result.stderr, result.stdout))
                return result.stdout.strip()

            def state(launcher, center):
                self.assertEqual(call("launcher", "isOpen"), str(launcher).lower())
                self.assertEqual(call("controlcenter", "isOpen"), str(center).lower())

            with (home / "shell.log").open("w+") as log:
                proc = subprocess.Popen(["qs"], env=env, cwd=home, stdout=log, stderr=log)
                try:
                    deadline = time.monotonic() + 15
                    while call("style", "current", check=False) != "glass":
                        if proc.poll() is not None or time.monotonic() > deadline:
                            self.fail("Shell did not start or register IPC")
                        time.sleep(0.1)
                    state(False, False)
                    # Inspect the registry without invoking lock, capture or power actions.
                    registry = subprocess.run(["qs", "ipc", "show"], env=env, cwd=home,
                                              capture_output=True, text=True, timeout=5, check=True).stdout
                    expected = {
                        "launcher": "toggle isOpen",
                        "controlcenter": "toggle open search isOpen current",
                        "lock": "lock",
                        "style": "set cycle current effective",
                        "dnd": "toggle enable disable set status",
                        "notifications": "open clear count",
                        "screenshot": "captureArea captureScreen captureWindow recordStart recordStop "
                                      "recordToggle status setDirectory setRecordingDirectory",
                        "widgetedit": "toggle setEnabled reset",
                    }
                    for name in ("clipboard", "calendar", "thememenu", "weather", "playerpopup",
                                 "networkpopup", "audiopopup", "powermenu"):
                        expected[name] = "toggle"
                    blocks = re.split(r"\btarget\s+(\w+)", registry)
                    targets = dict(zip(blocks[1::2], blocks[2::2]))
                    for name, commands in expected.items():
                        self.assertIn(name, targets, registry)
                        for command in commands.split():
                            self.assertRegex(targets[name], rf"\b{command}\s*\(")
                    for target in ("launcher", "controlcenter"):
                        call(target, "toggle")
                        state(target == "launcher", target == "controlcenter")
                        call(target, "toggle")
                        state(False, False)
                    call("launcher", "toggle")
                    call("controlcenter", "toggle")
                    state(False, True)
                    call("launcher", "toggle")
                    state(True, False)
                    for page in ("bluetooth", "network", "colors", "fonts", "studio", "appthemes", "power", "updates", "shellupdates", "capture", "profiles", "extensions", "automation", "diagnostics", "general"):
                        call("controlcenter", "open", page)
                        self.assertEqual(call("controlcenter", "current"), page)
                    call("controlcenter", "open", "unknown")
                    self.assertEqual(call("controlcenter", "current"), "general")
                    state(False, True)
                    call("controlcenter", "toggle")
                    call("controlcenter", "search", "test")
                    state(False, True)

                    if os.getenv("FENESTRA_TEST_LAUNCHER_KEYS") == "1":
                        self.assertIsNotNone(shutil.which("wtype"), "wtype is required for launcher keyboard tests")

                        def keys(*args):
                            subprocess.run(["wtype", *args], env=env, cwd=home, check=True,
                                           capture_output=True, timeout=5)

                        def open_launcher():
                            call("launcher", "toggle")
                            state(True, False)

                        def assert_settings_route(query, page):
                            open_launcher()
                            keys("-s", "250", query, "-k", "Return")
                            deadline = time.monotonic() + 4
                            while call("controlcenter", "isOpen") != "true" and time.monotonic() < deadline:
                                time.sleep(0.05)
                            state(False, True)
                            self.assertEqual(call("controlcenter", "current"), page)

                        # Layout Studio navigates from the launcher and uses the existing
                        # config files. Test in this isolated XDG directory only.
                        assert_settings_route(": layout studio", "layoutstudio")
                        dock_path = shell / "dock-config.json"
                        widgets_path = shell / "widget-config.json"
                        bar_path = shell / "bar-config.json"
                        baseline_bar = bar_path.read_bytes() if bar_path.exists() else None
                        baseline_widgets = widgets_path.read_bytes() if widgets_path.exists() else None
                        baseline_dock = json.loads(dock_path.read_text())["enabled"] if dock_path.exists() else False
                        keys("-s", "250", "-k", "Right", "-k", "Home", "-k", "Return", "-s", "100")
                        deadline = time.monotonic() + 4
                        while time.monotonic() < deadline:
                            if dock_path.exists() and json.loads(dock_path.read_text())["enabled"] != baseline_dock:
                                break
                            time.sleep(0.05)
                        self.assertNotEqual(json.loads(dock_path.read_text())["enabled"], baseline_dock)
                        self.assertEqual(bar_path.read_bytes() if bar_path.exists() else None, baseline_bar)
                        self.assertEqual(widgets_path.read_bytes() if widgets_path.exists() else None, baseline_widgets)
                        keys("-s", "150", "-k", "Home", "-k", "Return", "-s", "250")
                        self.assertEqual(json.loads(dock_path.read_text())["enabled"], baseline_dock)

                        # Reopen first, establishing sidebar focus in both the
                        # shell and Wayland before testing the final grid row.
                        call("controlcenter", "open", "layoutstudio")
                        keys("-s", "250", "-k", "Right", "-k", "End", "-s", "150",
                             "-k", "Return", "-s", "150")
                        deadline = time.monotonic() + 4
                        while call("controlcenter", "current") != "widgets" and time.monotonic() < deadline:
                            time.sleep(0.05)
                        self.assertEqual(call("controlcenter", "current"), "widgets")

                        # Check shell-level focus handoff and real key delivery in all styles.
                        for style_name, query, page in (
                            ("glass", ": шрифт", "fonts"),
                            ("material", ": dnd", "notifications"),
                            ("classic", ": updates", "updates"),
                            ("classic", ": fenestra updates", "shellupdates"),
                            ("classic", ": diagnostics", "diagnostics"),
                        ):
                            call("style", "set", style_name)
                            self.assertEqual(call("style", "current"), style_name)
                            assert_settings_route(query, page)

                        # The unfiltered mode lists existing page IDs in sidebar order.
                        open_launcher()
                        keys("-s", "250", ":", "-k", "Down", "-k", "Return")
                        time.sleep(0.2)
                        state(False, True)
                        self.assertEqual(call("controlcenter", "current"), "bluetooth")

                        # No result is not selectable. A nested prefix is still settings text.
                        open_launcher()
                        keys("-s", "250", ": > touch launcher-settings-sentinel", "-k", "Return")
                        state(True, False)
                        self.assertFalse((home / "launcher-settings-sentinel").exists())
                        # A virtual keyboard is a new Wayland object on every wtype call.
                        # Wait for the key event to reach Qt before inspecting visibility.
                        keys("-s", "150", "-k", "Escape", "-s", "100")
                        deadline = time.monotonic() + 4
                        while call("launcher", "isOpen") == "true" and time.monotonic() < deadline:
                            time.sleep(0.05)
                        state(False, False)

                        # Theme Studio uses the live shell but does not touch files
                        # until the user activates Apply.
                        config_paths = {
                            key: shell / key for key in ("ui-style.json", "matugen-colors.json",
                                                         "color-presets.json", "font-config.json")
                        }

                        def wait_until(predicate):
                            deadline = time.monotonic() + 4
                            while time.monotonic() < deadline:
                                if predicate():
                                    return
                                time.sleep(0.05)
                            self.assertTrue(predicate())

                        def config_bytes():
                            return {key: path.read_bytes() if path.exists() else None
                                    for key, path in config_paths.items()}

                        def current_style_file():
                            return json.loads(config_paths["ui-style.json"].read_text())["uiStyle"]

                        def stage_material_and_palette():
                            # Enter the intentionally collapsed editor via the shelf's
                            # Compose action, then stage style and palette with real keys.
                            keys("-s", "250", "-k", "Right", "-k", "Return", "-k", "Down",
                                 "-k", "Right", "-k", "Right", "-k", "Return", "-k", "Down",
                                 "-k", "Return", "-s", "100")
                            wait_until(lambda: call("style", "effective") == "material")
                            self.assertEqual(call("style", "current"), "glass")
                            self.assertEqual(config_bytes(), baseline)

                        def stage_font_and_scale():
                            # At 100%, the six built-in palettes plus Current run
                            # across three rows, then come the Font and Scale grids.
                            keys("-s", "150", "-k", "Down", "-k", "Down", "-k", "Down",
                                 "-k", "Right", "-k", "Return", "-k", "End", "-k", "Up",
                                 "-k", "Right", "-k", "Right", "-k", "Right", "-k", "Right",
                                 "-k", "Return", "-s", "200")
                            self.assertEqual(config_bytes(), baseline)

                        def studio_frame(scale):
                            output = os.getenv("FENESTRA_TEST_STUDIO_FRAMES")
                            if not output:
                                return None
                            path = Path(output) / f"theme-studio-{scale}.png"
                            path.parent.mkdir(parents=True, exist_ok=True)
                            subprocess.run(["grim", str(path)], env=env, check=True,
                                           capture_output=True, timeout=5)
                            data = path.read_bytes()
                            self.assertTrue(data.startswith(b"\x89PNG\r\n\x1a\n"))
                            self.assertGreater(len(data), 10_000)
                            return data

                        call("style", "set", "glass")
                        wait_until(lambda: current_style_file() == "glass")
                        # Allow existing default config initialization to settle.
                        time.sleep(0.25)
                        baseline = config_bytes()
                        # Retired tools must not appear in launcher discovery, but
                        # explicit IPC links remain compatible with saved workflows.
                        for query in (": theme studio", ": automation", ": extensions", ": profiles", ": capture"):
                            open_launcher()
                            keys("-s", "250", query, "-k", "Return")
                            state(True, False)
                            call("launcher", "toggle")
                            state(False, False)
                        call("controlcenter", "open", "studio")
                        state(False, True)
                        self.assertEqual(call("controlcenter", "current"), "studio")
                        stage_material_and_palette()
                        frame100 = studio_frame(100)
                        stage_font_and_scale()
                        # Bring the action row on-screen at the larger preview size.
                        keys("-s", "150", "-k", "End", "-s", "200")
                        frame150 = studio_frame(150)
                        if frame100 is not None:
                            self.assertNotEqual(frame100, frame150)
                        keys("-s", "150", "-k", "Left", "-k", "Return", "-s", "100")
                        wait_until(lambda: call("style", "effective") == "glass")
                        state(False, True)
                        self.assertEqual(config_bytes(), baseline)

                        call("controlcenter", "open", "studio")
                        stage_material_and_palette()
                        keys("-s", "150", "-k", "Escape", "-s", "100")
                        wait_until(lambda: call("style", "effective") == "glass")
                        state(False, True)
                        self.assertEqual(config_bytes(), baseline)

                        call("controlcenter", "open", "studio")
                        stage_material_and_palette()
                        call("controlcenter", "open", "fonts")
                        wait_until(lambda: call("style", "effective") == "glass")
                        self.assertEqual(config_bytes(), baseline)

                        call("controlcenter", "open", "studio")
                        stage_material_and_palette()
                        call("controlcenter", "toggle")
                        state(False, False)
                        self.assertEqual(call("style", "effective"), "glass")
                        self.assertEqual(config_bytes(), baseline)

                        call("controlcenter", "open", "studio")
                        stage_material_and_palette()
                        stage_font_and_scale()
                        keys("-s", "150", "-k", "End", "-k", "Return", "-s", "100")
                        wait_until(lambda: current_style_file() == "material")
                        wait_until(lambda: config_bytes()["font-config.json"] != baseline["font-config.json"])
                        font = json.loads(config_paths["font-config.json"].read_text())
                        self.assertEqual(font["family"], "FiraCode Nerd Font")
                        self.assertEqual(font["scale"], 1.5)
                        wait_until(lambda: config_bytes()["color-presets.json"] != baseline["color-presets.json"])
                        self.assertEqual(call("style", "current"), "material")
                        self.assertEqual(call("style", "effective"), "material")
                        self.assertEqual(json.loads(config_paths["color-presets.json"].read_text())["active"],
                                         "kanagawa")
                        colors = json.loads(config_paths["matugen-colors.json"].read_text())
                        self.assertEqual(colors["bg"].lower(), "#1f1f28")
                        call("controlcenter", "toggle")
                        state(False, False)
                        self.assertEqual(call("style", "effective"), "material")
                except Exception:
                    log.seek(0)
                    print(log.read()[-4000:])
                    raise
                finally:
                    proc.terminate()
                    try:
                        proc.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait()
