"""Exercise data-only extension discovery, grants and isolated Control Center activation."""
import copy
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

from qml_fixture import stage_fixture


ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("fenestra_extensions", ROOT / "shell/tools/extensions.py")
ext = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ext)
SAMPLE = ROOT / "shell/examples/extensions/fenestra.studio.json"


class ExtensionBrokerTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.paths = (self.root / "bundled", self.root / "config", self.root / "state")
        self.folder = self.paths[1] / "fenestra/extensions"
        self.folder.mkdir(parents=True)
        self.sample = json.loads(SAMPLE.read_bytes())
        self.user = dict(self.sample, id="my.desk")
        self.manifest = self.folder / "my.desk.json"
        self.manifest.write_text(json.dumps(self.user))
        builtin = self.paths[0] / "examples/extensions"
        builtin.mkdir(parents=True)
        shutil.copyfile(SAMPLE, builtin / SAMPLE.name)

    def result(self, *args):
        return ext.snapshot(self.paths, list(args or ["list"]))

    def entry(self, ident="my.desk"):
        return next(e for e in self.result()["entries"] if e["id"] == ident)

    def test_api_pages_are_real_internal_routes(self):
        routes = set(re.findall(r'id: "(\w+)", file: "\w+Page.qml"', (ROOT / "shell/ControlCenter.qml").read_text()))
        self.assertTrue(ext.PAGES <= routes, ext.PAGES - routes)
        self.assertNotIn("updates", ext.PAGES)
        self.assertNotIn("shellupdates", ext.PAGES)

    def test_documented_user_example_is_loadable(self):
        path = ROOT / "docs/examples/study.desk.json"
        entry = ext.checked(ext.parse_bytes(path.read_bytes()), path.name, "user")
        self.assertEqual([(a["id"], a["page"]) for a in entry["aliases"]], [("study.desk/type", "fonts")])

    def test_bundled_and_local_off_without_creating_state(self):
        r = self.result()
        self.assertEqual((r["apiVersion"], r["warnings"], r["error"]), (1, [], ""))
        self.assertEqual([(i["origin"], i["enabled"]) for i in r["entries"]],
                         [("bundled", False), ("user", False)])
        self.assertFalse(self.paths[2].exists())

    def test_independent_persisted_grants_and_revocation(self):
        a, b = self.entry(), self.entry("fenestra.studio")
        for record in (a, b):
            self.assertEqual(self.result("enable", record["id"], record["digest"])["error"], "")
        self.assertEqual([e["enabled"] for e in self.result()["entries"]], [True, True])
        grant = self.paths[2].joinpath(*ext.GRANTS, "my.desk.grant")
        self.assertEqual(stat.S_IMODE(grant.stat().st_mode), 0o600)
        self.assertEqual(self.result("disable", a["id"])["error"], "")
        self.assertEqual([e["enabled"] for e in self.result()["entries"]], [True, False])
        self.assertFalse(grant.exists())
        self.assertEqual(self.result("disable", a["id"])["error"], "")

    def test_edit_invalidates_approval_and_rejects_stale_click(self):
        original = self.entry()["digest"]
        self.result("enable", "my.desk", original)
        self.user["aliases"][0]["page"] = "fonts"
        self.manifest.write_text(json.dumps(self.user))
        updated = self.entry()
        self.assertTrue(updated["changed"])
        self.assertFalse(updated["enabled"])
        self.assertEqual(self.result("enable", "my.desk", original)["error"], "changed")
        self.assertFalse(self.entry()["enabled"])
        self.result("enable", "my.desk", updated["digest"])
        self.assertTrue(self.entry()["enabled"])

    def test_rejects_unknown_permissions_actions_markup_and_duplicate_ids(self):
        def set_value(manifest, path, value):
            for key in path[:-1]:
                manifest = manifest[key]
            manifest[path[-1]] = value
        cases = [
            (["apiVersion"], True, "version"), (["apiVersion"], 3, "version"),
            (["capabilities"], ["launcher.alias", "other"], "capability"),
            (["entrypoint"], "unused.qml", "schema"), (["id"], "someone.else", "id"),
            (["aliases", 0, "command"], "unsupported", "schema"),
            (["aliases", 0, "page"], "https://example.invalid", "page"),
            (["aliases", 0, "page"], ["fonts"], "page"),
            (["aliases", 0, "title"], "<b>Rich</b>", "text"),
            (["aliases", 0, "title"], "Hidden\u202edirection", "text"),
            (["aliases", 0, "keywords"], ["x" * 33], "text"),
            (["aliases", 1, "id"], "palette", "aliases"),
        ]
        for path, value, reason in cases:
            with self.subTest(path=path, reason=reason):
                data = copy.deepcopy(self.user)
                set_value(data, path, value)
                self.manifest.write_text(json.dumps(data))
                entry = self.result()["entries"][1]
                self.assertEqual((entry["error"], entry["aliases"], entry["enabled"]), (reason, [], False))

    def test_widget_examples_and_grants_are_tied_to_reviewed_descriptors(self):
        for folder, filename, origin in [(ROOT / "docs/examples", "reading.shelf.json", "user"),
                                        (SAMPLE.parent, "fenestra.desk.json", "bundled")]:
            raw = ext.parse_bytes((folder / filename).read_bytes())
            with self.subTest(origin=origin):
                e = ext.checked(raw, filename, origin)
                self.assertEqual(e["capabilities"], ["widget.display"])
                self.assertFalse(e["aliases"])
                self.assertTrue(all(w["id"].startswith(e["id"] + "/") for w in e["widgets"]))
        data = dict(ext.parse_bytes((ROOT / "docs/examples/reading.shelf.json").read_bytes()), id="my.desk")
        self.manifest.write_text(json.dumps(data))
        before = self.entry()
        self.assertFalse(before["enabled"])
        self.assertEqual({w["kind"] for w in before["widgets"]}, {"text", "icon", "value", "status", "progress"})
        self.result("enable", "my.desk", before["digest"])
        self.assertTrue(self.entry()["enabled"])
        data["widgets"][0]["source"] = "clock.date"
        self.manifest.write_text(json.dumps(data))
        self.assertTrue(self.entry()["changed"])
        self.assertFalse(self.entry()["enabled"])
        self.assertEqual(self.result("enable", "my.desk", before["digest"])["error"], "changed")
        data.update(capabilities=["widget.display", "launcher.alias"], aliases=self.user["aliases"])
        self.manifest.write_text(json.dumps(data))
        self.assertEqual(len(self.entry()["aliases"]), len(self.user["aliases"]))
        self.assertFalse(self.entry()["enabled"])

    def test_widget_kind_source_placement_fields_and_budgets_fail_closed(self):
        base = dict(ext.parse_bytes((ROOT / "docs/examples/reading.shelf.json").read_bytes()), id="my.desk")
        first = base["widgets"][0]
        cases = [
            (dict(widgets=[dict(first, kind="custom")]), "widget-kind"),
            (dict(widgets=[dict(first, icon="unregistered")]), "widget-icon"),
            (dict(widgets=[dict(first, placement="bar")]), "widget-placement"),
            (dict(widgets=[dict(first, source=["other"])]), "widget-source"),
            (dict(widgets=[dict(first, source="clipboard")]), "widget-source"),
            (dict(widgets=[dict(first, kind="progress")]), "widget-source"),
            (dict(widgets=[dict(first, command="unsupported")]), "schema"),
            (dict(widgets=[dict(first, component="custom.qml")]), "schema"),
            (dict(widgets=[dict(first, url="https://invalid.example")]), "schema"),
            (dict(widgets=[dict(first, text="ignored")]), "schema"),
            (dict(widgets=[dict(first, label="<i>not plain</i>")]), "text"),
            (dict(widgets=[dict(first, id="bad/id")]), "widgets"),
            (dict(widgets=[first, first]), "widgets"), (dict(widgets=[]), "widgets"),
            (dict(widgets=[dict(first, id="n"+str(i)) for i in range(7)]), "widgets"),
            (dict(capabilities=["widget.display", {"read": True}]), "capability"),
            (dict(capabilities=["widget.display", "widget.display"]), "capability"),
            (dict(capabilities=["launcher.alias"]), "capability"),
            (dict(capabilities=["widget.display", "launcher.alias"]), "schema"),
            (dict(aliases=self.user["aliases"]), "schema"), (dict(apiVersion=1), "capability"),
        ]
        for change, expected in cases:
            with self.subTest(change=change):
                self.manifest.write_text(json.dumps(dict(base, **change)))
                entry = self.result()["entries"][1]
                self.assertEqual((entry["error"], entry["widgets"], entry["enabled"]), (expected, [], False))

    def test_multiple_bad_manifests_do_not_hide_healthy_sample(self):
        # A stale/invalid extension and a nonregular file are diagnosed individually.
        record = self.entry("fenestra.studio")
        self.result("enable", record["id"], record["digest"])
        for name, data in [("raw", b"\xff"), ("duplicate", b'{"a":1,"a":2}'),
                           ("large", b" " * (ext.MAX_BYTES + 1)), ("deep", b"[" * 1500)]:
            (self.folder / (name + ".json")).write_bytes(data)
        (self.folder / "link.json").symlink_to(self.manifest)
        os.mkfifo(self.folder / "pipe.json")
        (self.folder / "untrusted.qml").write_text("ignored")
        entries = self.result()["entries"]
        errors = {e["name"]: e["error"] for e in entries if e["error"]}
        self.assertEqual(errors, {"deep.json": "json", "duplicate.json": "json", "large.json": "size",
                                  "link.json": "file", "pipe.json": "file", "raw.json": "json"})
        self.assertTrue(entries[0]["enabled"])

    def test_reserved_names_files_and_directory_boundaries(self):
        shadow = self.folder / SAMPLE.name
        shadow.write_bytes(SAMPLE.read_bytes())
        self.assertEqual(next(e for e in self.result()["entries"] if e["name"] == SAMPLE.name)["error"], "namespace")
        shadow.unlink()
        moved = self.root / "other-folder"
        self.folder.rename(moved)
        self.folder.symlink_to(moved, target_is_directory=True)
        r = self.result()
        self.assertEqual(([e["id"] for e in r["entries"]], r["warnings"]), (["fenestra.studio"], ["directory"]))

    def test_oversubscribed_local_directory_preserves_bundled_data(self):
        for i in range(ext.MAX_FILES + 1):
            (self.folder / f"unused{i}.json").write_text("{}")
        r = self.result()
        self.assertEqual(([e["id"] for e in r["entries"]], r["warnings"]), (["fenestra.studio"], ["directory-limit"]))

    def test_invalid_or_symlinked_grant_cannot_enable_and_can_be_recovered(self):
        record = self.entry()
        self.result("enable", record["id"], record["digest"])
        grant = self.paths[2].joinpath(*ext.GRANTS, "my.desk.grant")
        target = self.root / "unrelated"
        target.write_text("unchanged")
        grant.unlink()
        grant.symlink_to(target)
        self.assertFalse(self.entry()["enabled"])
        self.assertTrue(self.entry()["changed"])
        self.assertEqual(self.result("enable", record["id"], record["digest"])["error"], "")
        self.assertTrue(self.entry()["enabled"])
        self.assertEqual(target.read_text(), "unchanged")

    def test_revocation_after_removal_and_bad_cli_args(self):
        record = self.entry()
        self.result("enable", record["id"], record["digest"])
        self.manifest.unlink()
        self.assertEqual(self.result("disable", "my.desk")["error"], "")
        self.manifest.write_text(json.dumps(self.user))
        self.assertFalse(self.entry()["enabled"])
        self.assertEqual(self.result("disable", "../bad")["error"], "id")
        self.assertEqual(self.result("unsupported")["error"], "request")

    def test_kill_switch_short_circuits_broker(self):
        proc = subprocess.run([sys.executable, "-I", "-B", "-S", ext.__file__, "enable", "my.desk", "0" * 64],
                              check=True, capture_output=True, env=dict(os.environ, HOME=str(self.root),
                              XDG_CONFIG_HOME=str(self.paths[1]), XDG_STATE_HOME=str(self.paths[2]),
                              FENESTRA_NO_EXTENSIONS="1"))
        result = json.loads(proc.stdout)
        self.assertEqual((result["entries"], result["error"]), ([], "disabled"))
        self.assertFalse(self.paths[2].exists())


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class ExtensionManagerTests(unittest.TestCase):
    def test_keyboard_enable_resolve_disable_and_worker_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / "config"
            shell = shutil.copytree(ROOT / "shell", config / "quickshell")
            script = stage_fixture(shell, "extensions.qml")
            folder = config / "fenestra/extensions"
            folder.mkdir(parents=True)
            (folder / "bad.json").write_text("{}")
            runtime = home / "run"
            runtime.mkdir(mode=0o700)
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config), XDG_CACHE_HOME=str(home / "cache"),
                       XDG_RUNTIME_DIR=str(runtime), XDG_STATE_HOME=str(home / "state"), XDG_DATA_HOME=str(home / "data"),
                       QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", FENESTRA_NO_EXTENSIONS="0",
                       FENESTRA_NIRI_GLASS="0", FENESTRA_NO_SHELL_UPDATE_CHECK="1", FENESTRA_TEST_BROKER_FAILURE="0")
            # Offscreen Qt; no contacts with the active desktop bus or compositor.
            for inherited in ("NIRI_SOCKET", "WAYLAND_DISPLAY", "DISPLAY"):
                env.pop(inherited, None)
            env["DBUS_SESSION_BUS_ADDRESS"] = "unix:path=" + str(runtime / "no-desktop-bus")
            def run():
                return subprocess.run(["qs", "-p", str(script)], cwd=home, env=env, text=True,
                                      stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=18)
            result = run()
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn("EXTENSION_MANAGER_OK", result.stdout)
            self.assertNotRegex(result.stdout, r"TypeError|ReferenceError|Binding loop")
            # A failing trusted worker cannot take down the QML shell.
            (shell / "tools/extensions.py").write_text("raise SystemExit(4)\n")
            env["FENESTRA_TEST_BROKER_FAILURE"] = "1"
            failed = run()
            self.assertEqual(failed.returncode, 0, failed.stdout)
            self.assertIn("EXTENSION_FAILURE_CONTAINED", failed.stdout)
