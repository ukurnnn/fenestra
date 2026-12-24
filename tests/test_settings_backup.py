"""Tests for shell/tools/settings-backup.py (export, import, reset, sanitize).

Run from the repository root:
    python3 -m unittest discover -s tests -v
"""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "shell"))  # config root that holds *.default.json

_spec = importlib.util.spec_from_file_location(
    "settings_backup", os.path.join(REPO, "tools", "settings-backup.py")
)
sb = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(sb)


def run_quietly(fn, *args):
    """Run a CLI command, capturing stdout; return (exit_code, stdout)."""
    out = io.StringIO()
    code = 0
    with contextlib.redirect_stdout(out):
        try:
            fn(*args)
        except SystemExit as e:
            code = e.code if isinstance(e.code, int) else 1
    return code, out.getvalue()


class PerUserDownloadsTests(unittest.TestCase):
    def test_relocated_xdg_user_dirs_and_home_with_spaces(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "Test Account"
            config = Path(tmp) / "XDG configs"
            downloads = home / "Мои файлы"
            downloads.mkdir(parents=True)
            config.mkdir()
            (config / "user-dirs.dirs").write_text('XDG_DOWNLOAD_DIR="$HOME/Мои файлы"\n', encoding="utf-8")
            with patch.dict(os.environ, {"HOME": str(home), "XDG_CONFIG_HOME": str(config),
                                         "XDG_DOWNLOAD_DIR": ""}):
                self.assertEqual(sb.downloads_dir(), str(downloads))

    def test_empty_or_relative_xdg_root_uses_current_home(self):
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp) / ".config"
            download = Path(tmp) / "Files"
            config.mkdir()
            download.mkdir()
            (config / "user-dirs.dirs").write_text('XDG_DOWNLOAD_DIR="$HOME/Files"\n', encoding="utf-8")
            for override in ("", "relative/path"):
                with self.subTest(override=override), patch.dict(os.environ, {
                    "HOME": tmp, "XDG_CONFIG_HOME": override, "XDG_DOWNLOAD_DIR": ""
                }):
                    self.assertEqual(sb.downloads_dir(), str(download))


class SanitizeTests(unittest.TestCase):
    def defaults(self, name):
        return sb.load_defaults(REPO, name)

    def test_monitor_placement_survives_sanitized_import(self):
        src = {"preferredOutput": "DP-2", "enabled": False, "outputProfiles": {
            "DP-2": {"position": "left", "enabled": False, "iconSize": 46, "ignored": []},
            "eDP-1": {"enabled": True}, "__proto__": {"enabled": True},
            "bad\nname": {"position": "left"}, "HDMI-A-1": {"position": "auto", "iconSize": 300},
        }}
        for role in ("bar", "dock"):
            with self.subTest(role=role):
                name = role + "-config.json"
                clean = sb.sanitize(name, src, self.defaults(name))
                primary = {"position": "left", "enabled": False}
                if role == "dock":
                    primary["iconSize"] = 46
                self.assertEqual(clean["preferredOutput"], "DP-2")
                self.assertEqual(clean["outputProfiles"], {"DP-2": primary, "eDP-1": {"enabled": True}})
                self.assertFalse(clean["enabled"])
                self.assertEqual(sb.sanitize(name, clean, self.defaults(name)), clean)
                legacy = sb.sanitize(name, {}, self.defaults(name))
                self.assertEqual(legacy["preferredOutput"], "")
                self.assertEqual(legacy["outputProfiles"], {})
                self.assertEqual(legacy["enabled"], role == "bar")

    def test_ui_style_clamps_numbers_and_rejects_nonfinite(self):
        obj = {"uiStyle": "glass", "uiStyleVersion": 4, "glassOpacity": 0.1,
               "glassHighlightStrength": float("nan"), "glassBorderStrength": 9}
        out = sb.sanitize("ui-style.json", obj, self.defaults("ui-style.json"))
        self.assertEqual(out["glassOpacity"], 0.5)          # clamped up to lo
        self.assertEqual(out["glassBorderStrength"], 1.0)   # clamped down to hi
        self.assertEqual(out["glassHighlightStrength"],     # NaN ignored -> default
                         self.defaults("ui-style.json")["glassHighlightStrength"])

    def test_ui_style_legacy_version_resets_glass_fields(self):
        out = sb.sanitize("ui-style.json", {"uiStyle": "glass", "glassOpacity": 0.6},
                          self.defaults("ui-style.json"))
        self.assertEqual(out["uiStyleVersion"], sb.UI_STYLE_VERSION)
        self.assertEqual(out["glassOpacity"], 0.75)
        self.assertEqual(out["glassPreset"], "balanced")

    def test_motion_preferences_migrate_and_roundtrip_without_enabling(self):
        name = "ui-style.json"
        defaults = self.defaults(name)
        legacy = sb.sanitize(name, {"uiStyleVersion": 6, "uiStyle": "material", "sheenEnabled": False}, defaults)
        self.assertEqual(legacy["uiStyleVersion"], 7)
        self.assertEqual((legacy["motionProfile"], legacy["motionSpeed"], legacy["sheenEnabled"]),
                         ("standard", 1.0, False))
        for profile in ("calm", "standard", "expressive", "reduced"):
            for speed in (.5, 1, 2):
                with self.subTest(profile=profile, speed=speed):
                    clean = sb.sanitize(name, dict(legacy, motionProfile=profile, motionSpeed=speed), defaults)
                    self.assertEqual((clean["motionProfile"], clean["motionSpeed"], clean["sheenEnabled"]),
                                     (profile, speed, False))
                    self.assertEqual(sb.sanitize(name, clean, defaults), clean)
        for value in (None, {}, [], "fast", True, False, float("nan"), float("inf"), -.5, 4, 10**1000):
            with self.subTest(speed=repr(value)[:80]):
                clean = sb.sanitize(name, dict(legacy, motionSpeed=value, motionProfile="bad"), defaults)
                self.assertEqual((clean["motionProfile"], clean["motionSpeed"], clean["sheenEnabled"]),
                                 ("standard", 1.0, False))

    def test_ui_style_infers_style_from_legacy_fields(self):
        d = self.defaults("ui-style.json")
        for legacy in ({"glassPreset": "obsidian"}, {"uiStyle": "obsidian"}, {"uiStyle": "material"}):
            self.assertEqual(sb.sanitize("ui-style.json", legacy, d)["uiStyle"], "material")
        self.assertEqual(sb.sanitize("ui-style.json", {"glassEnabled": True}, d)["uiStyle"], "glass")
        self.assertEqual(sb.sanitize("ui-style.json", {"glassEnabled": False}, d)["uiStyle"], "classic")
        self.assertEqual(sb.sanitize("ui-style.json", {"uiStyle": "neon"}, d)["uiStyle"], "classic")

    def test_dock_pinned_apps_are_normalized(self):
        obj = {"pinnedApps": ["  Firefox ", "firefox.desktop", "", 42, "kitty.desktop", "Kitty"]}
        out = sb.sanitize("dock-config.json", obj, self.defaults("dock-config.json"))
        self.assertEqual(out["pinnedApps"], ["firefox.desktop", "kitty.desktop"])

    def test_dock_icon_size_is_clamped_and_bools_rejected(self):
        d = self.defaults("dock-config.json")
        self.assertEqual(sb.sanitize("dock-config.json", {"iconSize": 500}, d)["iconSize"], 56)
        self.assertEqual(sb.sanitize("dock-config.json", {"iconSize": 1}, d)["iconSize"], 24)
        self.assertEqual(sb.sanitize("dock-config.json", {"iconSize": True}, d)["iconSize"], d["iconSize"])

    def test_bar_order_drops_unknown_modules_and_restores_window(self):
        obj = {"style": "bogus",
               "moduleOrder": {"left": ["workspaces", "mpris", "nope"], "center": ["clock"], "right": []}}
        out = sb.sanitize("bar-config.json", obj, self.defaults("bar-config.json"))
        self.assertNotEqual(out.get("style"), "bogus")
        self.assertEqual(out["moduleOrder"]["left"], ["workspaces", "window", "mpris"])
        self.assertNotIn("nope", out["moduleOrder"]["left"])

    def test_screenshot_directories_fall_back_and_lose_trailing_slash(self):
        d = self.defaults("screenshot-config.json")
        out = sb.sanitize("screenshot-config.json",
                          {"directory": "relative/path", "recordingDirectory": "/srv/rec///"}, d)
        self.assertEqual(out["directory"], "~/Pictures/Screenshots")
        self.assertEqual(out["recordingDirectory"], "/srv/rec")

    def test_notification_mute_preferences(self):
        name = "notification-config.json"
        defaults = self.defaults(name)
        legacy = sb.sanitize(name, {"configVersion": 1, "manualDnd": True}, defaults)
        self.assertEqual(legacy["mutedApps"], [])
        self.assertTrue(legacy["manualDnd"])
        self.assertEqual(sb.sanitize(name, {"mutedApps": "Mail"}, defaults)["mutedApps"], [])
        prefs = sb.sanitize(name, {"mutedApps": ["Mail", 42, " ", "Mail", {}, "Чат"]}, defaults)
        self.assertEqual(prefs["mutedApps"], ["Mail", "Чат"])
        self.assertEqual(sb.sanitize(name, prefs, defaults), prefs)

    def test_notification_schedule_validation(self):
        d = self.defaults("notification-config.json")
        bad = sb.sanitize("notification-config.json",
                          {"scheduleStart": "25:00", "scheduleEnd": "07:30"}, d)
        self.assertEqual((bad["scheduleStart"], bad["scheduleEnd"]), ("22:00", "07:30"))
        same = sb.sanitize("notification-config.json",
                           {"scheduleStart": "09:00", "scheduleEnd": "09:00"}, d)
        self.assertEqual((same["scheduleStart"], same["scheduleEnd"]), ("22:00", "08:00"))

    def test_widget_legacy_schema_is_migrated(self):
        d = self.defaults("widget-config.json")
        out = sb.sanitize("widget-config.json",
                          {"enabled": True, "variant": "stats", "position": "top-left"}, d)
        self.assertFalse(out["clocksEnabled"])
        self.assertTrue(out["statsEnabled"])
        self.assertEqual(out["statsPosition"], "top-left")

    def test_widget_grid_roundtrip_preserves_old_geometry(self):
        name = "widget-config.json"
        defaults = self.defaults(name)
        keys = ("gridVisible", "gridSnap", "gridSize")
        old = {k: v for k, v in defaults.items() if k not in keys}
        old.update(configVersion=6, clockStyle="analog", statsOrientation="column",
                   clockPosition="custom", statsPosition="custom", clockX=.371, clockY=.13,
                   statsX=.83, statsY=.216, statsScale=1.6, clockScale=.75)
        imported = sb.sanitize(name, old, defaults)
        self.assertEqual(imported, {**old, "configVersion": 7, "gridVisible": True,
                                    "gridSnap": True, "gridSize": 32})
        for size in (16, 24, 32, 48, 64):
            for visible, snap in ((False, True), (True, False), (False, False)):
                with self.subTest(grid=(visible, snap, size)):
                    prefs = dict(imported, gridVisible=visible, gridSnap=snap, gridSize=size)
                    self.assertEqual(sb.sanitize(name, dict(prefs, editMode=True), defaults), prefs)

    def test_widget_grid_import_rejects_bad_types_and_sizes(self):
        name = "widget-config.json"
        defaults = self.defaults(name)
        for v in ("16", 32.5, 65, True, False, None, [], {}, float("inf")):
            with self.subTest(value=v):
                clean = sb.sanitize(name, dict(gridSize=v, gridVisible=0, gridSnap="false"), defaults)
                self.assertEqual(clean, defaults)


class ModuleListTests(unittest.TestCase):
    def test_modules_match_bar_config_qml(self):
        """settings-backup MODULES must list exactly the modules BarConfig.qml knows about."""
        import re as _re
        with open(os.path.join(REPO, "BarConfig.qml"), encoding="utf-8") as f:
            qml = f.read()
        block = qml[qml.index("readonly property var moduleMeta"):]
        block = block[:block.index("})")]
        qml_modules = set(_re.findall(r"^\s+(\w+):\s*\{ name:", block, _re.M))
        self.assertEqual(set(sb.MODULES), qml_modules)

    def test_workspace_style_round_trip_and_migration(self):
        defaults = self.defaults_bar()
        for value in ("pills", "beads", "tabs", None, "removed-style", 123):
            with self.subTest(style=value):
                result = sb.sanitize("bar-config.json", {"workspaceStyle": value, "position": "left"}, defaults)
                self.assertEqual(result["workspaceStyle"], value if value in ("pills", "beads", "tabs") else "pills")
                self.assertEqual(result["position"], "left")
        self.assertEqual(sb.sanitize("bar-config.json", {"configVersion": 5}, defaults)["workspaceStyle"], "pills")

    def test_import_keeps_updates_module(self):
        d = self.defaults_bar()
        obj = {"moduleOrder": {"left": ["workspaces"], "center": ["clock"],
                               "right": ["volume", "updates", "power"]}}
        out = sb.sanitize("bar-config.json", obj, d)
        self.assertIn("updates", out["moduleOrder"]["right"])

    def defaults_bar(self):
        return sb.load_defaults(REPO, "bar-config.json")


class VersionTests(unittest.TestCase):
    """Versions written on import must match the shipped defaults (and Theme.qml / BarConfig.qml)."""

    def test_written_versions_match_defaults(self):
        self.assertEqual(sb.UI_STYLE_VERSION, sb.read_json(os.path.join(REPO, "ui-style.default.json"))["uiStyleVersion"])
        self.assertEqual(sb.BAR_CONFIG_VERSION, sb.read_json(os.path.join(REPO, "bar-config.default.json"))["configVersion"])

    def test_sanitize_output_has_current_versions(self):
        for name, key in (("ui-style.json", "uiStyleVersion"), ("bar-config.json", "configVersion"),
                          ("dock-config.json", "configVersion"), ("widget-config.json", "configVersion"),
                          ("notification-config.json", "configVersion"),
                          ("screenshot-config.json", "configVersion")):
            defaults = sb.load_defaults(REPO, name)
            out = sb.sanitize(name, {}, defaults)
            self.assertEqual(out[key], defaults[key], name)


class CommandTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.config = os.path.join(self.tmp.name, "config")
        self.downloads = os.path.join(self.tmp.name, "downloads")
        os.makedirs(self.downloads)
        os.makedirs(self.config)
        self._old_env = os.environ.get("XDG_DOWNLOAD_DIR")
        os.environ["XDG_DOWNLOAD_DIR"] = self.downloads
        self.addCleanup(self._restore_env)

    def _restore_env(self):
        if self._old_env is None:
            os.environ.pop("XDG_DOWNLOAD_DIR", None)
        else:
            os.environ["XDG_DOWNLOAD_DIR"] = self._old_env

    def write(self, path, obj):
        with open(path, "w", encoding="utf-8") as f:
            json.dump(obj, f)
        return path

    def test_export_writes_fenestra_backup_with_current_values(self):
        self.write(os.path.join(self.config, "bar-config.json"), {"style": "monolithic"})
        code, out = run_quietly(sb.cmd_export, self.config, REPO)
        self.assertEqual(code, 0)
        path = out.strip()
        self.assertTrue(path.startswith(self.downloads))
        self.assertTrue(os.path.basename(path).startswith("fenestra-backup-"))
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        self.assertEqual(data["app"], "fenestra")
        self.assertEqual(data["files"]["bar-config.json"]["style"], "monolithic")

    def test_export_twice_in_one_second_does_not_overwrite(self):
        code1, out1 = run_quietly(sb.cmd_export, self.config, REPO)
        code2, out2 = run_quietly(sb.cmd_export, self.config, REPO)
        self.assertEqual((code1, code2), (0, 0))
        self.assertNotEqual(out1.strip(), out2.strip())

    def test_import_round_trip_restores_settings(self):
        self.write(os.path.join(self.config, "dock-config.json"), {"iconSize": 40, "pinnedApps": ["kitty"]})
        widget = dict(sb.load_defaults(REPO, "widget-config.json"), gridVisible=False,
                      gridSnap=True, gridSize=48, clockPosition="custom", clockX=.371)
        self.write(os.path.join(self.config, "widget-config.json"), widget)
        _, out = run_quietly(sb.cmd_export, self.config, REPO)
        backup = out.strip()

        other = os.path.join(self.tmp.name, "other")
        code, _ = run_quietly(sb.cmd_import, backup, other, REPO)
        self.assertEqual(code, 0)
        with open(os.path.join(other, "dock-config.json"), encoding="utf-8") as f:
            restored = json.load(f)
        self.assertEqual(restored["iconSize"], 40)
        self.assertEqual(restored["pinnedApps"], ["kitty.desktop"])
        self.assertEqual(sb.read_json(os.path.join(other, "widget-config.json")), widget)

    def test_import_accepts_legacy_zabava_backup(self):
        legacy = self.write(os.path.join(self.tmp.name, "old.json"), {
            "app": "zabava", "version": 1,
            "files": {"dock-config.json": {"iconSize": 30}},
        })
        code, _ = run_quietly(sb.cmd_import, legacy, self.config, REPO)
        self.assertEqual(code, 0)

    def test_import_error_codes(self):
        self.assertEqual(run_quietly(sb.cmd_import, os.path.join(self.tmp.name, "missing.json"),
                                     self.config, REPO)[0], 2)
        broken = os.path.join(self.tmp.name, "broken.json")
        with open(broken, "w", encoding="utf-8") as f:
            f.write("{not json")
        self.assertEqual(run_quietly(sb.cmd_import, broken, self.config, REPO)[0], 3)
        foreign = self.write(os.path.join(self.tmp.name, "foreign.json"),
                             {"app": "other", "files": {}})
        self.assertEqual(run_quietly(sb.cmd_import, foreign, self.config, REPO)[0], 4)
        empty = self.write(os.path.join(self.tmp.name, "empty.json"),
                           {"app": "fenestra", "files": {"unknown.json": {}}})
        self.assertEqual(run_quietly(sb.cmd_import, empty, self.config, REPO)[0], 4)

    def test_reset_copies_defaults_into_config(self):
        self.write(os.path.join(self.config, "bar-config.json"), {"style": "full"})
        code, _ = run_quietly(sb.cmd_reset, self.config, REPO)
        self.assertEqual(code, 0)
        with open(os.path.join(self.config, "bar-config.json"), encoding="utf-8") as f:
            reset = json.load(f)
        self.assertEqual(reset, sb.read_json(os.path.join(REPO, "bar-config.default.json")))


if __name__ == "__main__":
    unittest.main()
