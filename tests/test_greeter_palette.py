"""Data-only greeter palette sharing tests; no system paths, sudo or compositor."""
import importlib.util
import json
import os
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

HELPER = Path(__file__).resolve().parents[1] / "shell/tools/greeter-palette.py"
spec = importlib.util.spec_from_file_location("greeter_palette", HELPER)
palette = importlib.util.module_from_spec(spec)
spec.loader.exec_module(palette)
COLORS = dict.fromkeys(palette.REQUIRED, "#abcDEF")
COLORS.update(overlay="#789abc", ignored="private/path", materialOnPrimary="#123456")


class GreeterPaletteTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        self.shared = self.base / "admin-root"
        self.shared.mkdir(mode=0o755)
        self.directory = self.shared / palette.SHARED_DIR
        self.directory.mkdir(mode=0o755)
        self.snapshot = self.directory / palette.PALETTE
        self.source = self.base / "source.json"
        self.source.write_text(json.dumps(COLORS))
        self.legacy = self.base / "legacy"
        self.legacy.mkdir()
        (self.legacy / palette.PALETTE).write_text('{"accent":"#abcdef"}')
        # Simulate ownership of the fixed parent only. Real descriptor and
        # symlink/permission checks still run with actual temporary files.
        self.admin = os.geteuid() + 1
        self.parent_inode = self.shared.stat().st_ino
        fstat = os.fstat

        def fake_admin(fd):
            info = fstat(fd)
            if info.st_ino == self.parent_inode:
                return SimpleNamespace(st_uid=self.admin, st_mode=info.st_mode)
            return info

        self.addCleanup(patch.stopall)
        patch.object(palette.os, "fstat", side_effect=fake_admin).start()
        patch.dict(os.environ, XDG_CONFIG_HOME=str(self.base / "config"),
                   XDG_CACHE_HOME=str(self.base / "cache")).start()

    def publish(self):
        return palette.publish(self.shared, self.admin, [self.source])

    def read(self):
        return palette.shared_palette(self.shared, self.admin)

    def test_requires_explicit_owner_and_exports_only_hex_roles(self):
        self.assertTrue(self.publish())
        self.assertEqual(self.read(), palette.sanitize(COLORS))
        self.assertNotIn("ignored", json.loads(self.snapshot.read_text()))
        self.assertEqual(self.read()["materialBorder"], "#789abc")
        self.assertEqual(self.snapshot.stat().st_mode & 0o777, 0o644)
        inode = self.snapshot.stat().st_ino
        self.assertTrue(self.publish())
        self.assertEqual(self.snapshot.stat().st_ino, inode)
        # Another session account cannot publish to the shared directory.
        with patch.object(palette.os, "geteuid", return_value=os.geteuid() + 2):
            self.assertFalse(self.publish())

    def test_atomic_update_replaces_only_snapshot(self):
        self.assertTrue(self.publish())
        old = self.snapshot.stat().st_ino
        changed = dict(COLORS, accent="#000011")
        self.source.write_text(json.dumps(changed))
        self.assertTrue(self.publish())
        self.assertNotEqual(self.snapshot.stat().st_ino, old)
        self.assertEqual(self.read()["accent"], "#000011")
        self.assertEqual(sorted(self.directory.iterdir()), [self.snapshot])

    def test_rejects_bad_source_without_overwriting_previous_snapshot(self):
        self.assertTrue(self.publish())
        original = self.snapshot.read_bytes()
        for bad in ("{}", "[]", "not-json", '{"bg":"#001122"}', " " * (palette.LIMIT + 1)):
            with self.subTest(bad=bad[:20]):
                self.source.write_text(bad)
                self.assertFalse(self.publish())
                self.assertEqual(self.snapshot.read_bytes(), original)

    def test_missing_invalid_and_oversized_snapshot_fall_back(self):
        for bad in (None, "", "not-json", '{"accent":"#abcDEF"}',
                    json.dumps(dict(COLORS, bg="#nothex")),
                    "x" * (palette.LIMIT + 1)):
            with self.subTest(bad=str(bad)[:20]):
                if bad is None:
                    self.snapshot.unlink(missing_ok=True)
                else:
                    self.snapshot.write_text(bad)
                self.assertIsNone(self.read())
                self.assertEqual(palette.login_palette(self.legacy, self.shared, self.admin),
                                 {"accent": "#abcdef"})

    def test_symlink_fifo_and_hardlink_rejected_and_target_unmodified(self):
        self.snapshot.symlink_to(self.source)
        original = self.source.read_bytes()
        self.assertIsNone(self.read())
        self.assertTrue(self.publish())
        self.assertFalse(self.snapshot.is_symlink())
        self.assertEqual(self.source.read_bytes(), original)
        self.snapshot.unlink()
        os.mkfifo(self.snapshot)
        self.assertIsNone(self.read())
        self.snapshot.unlink()
        os.link(self.source, self.snapshot)
        self.assertIsNone(self.read())

    def test_untrusted_root_directory_and_file_permissions(self):
        self.assertTrue(self.publish())
        self.shared.chmod(0o777)
        self.assertIsNone(self.read())
        self.assertFalse(self.publish())
        self.shared.chmod(0o755)
        self.directory.chmod(0o777)
        self.assertIsNone(self.read())
        self.assertFalse(self.publish())
        self.directory.chmod(0o755)
        self.snapshot.chmod(0o666)
        self.assertIsNone(self.read())

    def test_root_and_share_symlinks_are_never_followed(self):
        alias = self.base / "alias"
        alias.symlink_to(self.shared, target_is_directory=True)
        self.assertIsNone(palette.shared_palette(alias, self.admin))
        self.assertTrue(self.publish())
        original = self.directory.rename(self.base / "original")
        self.directory.symlink_to(original, target_is_directory=True)
        self.assertFalse(self.publish())
        self.assertIsNone(self.read())

    def test_old_publisher_owned_snapshot_is_not_read(self):
        self.assertTrue(self.publish())
        real_fstat = os.fstat
        inode = self.snapshot.stat().st_ino

        def old_owner(fd):
            info = real_fstat(fd)
            if getattr(info, "st_ino", None) == inode:
                return SimpleNamespace(st_ino=inode, st_uid=os.geteuid() + 3,
                                       st_mode=info.st_mode, st_nlink=info.st_nlink,
                                       st_size=info.st_size)
            return info

        with patch.object(palette.os, "fstat", side_effect=old_owner):
            self.assertIsNone(self.read())
            self.assertEqual(palette.login_palette(self.legacy, self.shared, self.admin),
                             {"accent": "#abcdef"})

    def test_legacy_config_symlink_cannot_escape_greeter_directory(self):
        real = self.base / "not-greeter-home"
        real.mkdir()
        (real / palette.PALETTE).write_text('{"accent":"#ff0000"}')
        link = self.base / "symlinked-legacy"
        link.symlink_to(real, target_is_directory=True)
        self.assertEqual(palette.login_palette(link, self.shared, self.admin), {})

    def test_disabled_or_missing_share_and_legacy_default(self):
        self.assertTrue(self.publish())
        self.assertIsNone(palette.shared_palette(self.shared, os.geteuid()))
        self.assertIsNone(palette.shared_palette(self.base / "missing", self.admin))
        self.assertEqual(palette.login_palette(self.base / "missing", self.base / "missing"),
                         {})


if __name__ == "__main__":
    unittest.main()
