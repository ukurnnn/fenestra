"""Exercise deployment against disposable copies and linked checkouts."""
import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location(
    "maintenance", Path(__file__).resolve().parents[1] / "shell/tools/maintenance.py")
maintenance = importlib.util.module_from_spec(spec)
spec.loader.exec_module(maintenance)


class MaintenanceTests(unittest.TestCase):
    def test_roundtrip(self):
        for linked in (False, True):
            with self.subTest(linked=linked), tempfile.TemporaryDirectory() as tmp:
                directory = Path(tmp)
                target = directory / "quickshell"
                old = directory / "checkout" if linked else target
                old.mkdir()
                if linked:
                    target.symlink_to(old)
                (old / "shell.qml").write_text("previous")
                (old / "BarConfig.qml").touch()
                (old / "language.json").write_text('{"language":"ru"}')
                old_release = '{"tag":"v0.1.0","revision":"old"}\n'
                (old / "release-version.json").write_text(old_release)
                widget = '{"configVersion":6,"clockPosition":"custom","clockX":0.371}'
                (old / "widget-config.json").write_text(widget)
                (old / "profiles").mkdir()
                (old / "profiles/work.json").write_text("{}")
                with patch.object(maintenance, "exchange", side_effect=OSError):
                    with self.assertRaises(OSError):
                        maintenance.update(target)
                self.assertEqual((target / "shell.qml").read_text(), "previous")
                self.assertEqual((target / "release-version.json").read_text(), old_release)
                slot = maintenance.update(target)
                self.assertEqual((target / "profiles/work.json").read_text(), "{}")
                self.assertEqual((target / "language.json").read_text(), '{"language":"ru"}')
                self.assertEqual((target / "widget-config.json").read_text(), widget)
                self.assertEqual((target / "release-version.json").read_bytes(),
                                 (maintenance.SOURCE / "release-version.json").read_bytes())
                self.assertFalse(target.is_symlink())
                maintenance.rollback(target, slot)
                self.assertEqual(target.is_symlink(), linked)
                self.assertEqual((target / "shell.qml").read_text(), "previous")
                self.assertEqual((target / "release-version.json").read_text(), old_release)
