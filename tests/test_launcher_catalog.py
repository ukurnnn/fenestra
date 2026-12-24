"""Conservative desktop entry validation never invokes a launch command."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

TOOLS = Path(__file__).resolve().parents[1] / "shell" / "tools"
sys.path.insert(0, str(TOOLS))
import launcher_catalog as catalog
sys.path.pop(0)


class LauncherCatalogTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.user = self.root / "user/applications"
        self.system = self.root / "system/applications"
        self.user.mkdir(parents=True)
        self.system.mkdir(parents=True)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        for name in ("env", "flatpak", "steam", "sh", "wine", "valid"):
            (self.bin / name).symlink_to("/usr/bin/true")
        en = patch.dict(os.environ, PATH=str(self.bin), XDG_DATA_HOME=str(self.user.parent),
                        XDG_DATA_DIRS=str(self.system.parent))
        en.start()
        self.addCleanup(en.stop)

    def desktop(self, ident, exec_value="/usr/bin/true", *, root=None, extra=""):
        path = (root or self.user) / (ident + ".desktop")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("[Desktop Entry]\nType=Application\nName=Fixture\nExec=" + exec_value + "\n" + extra)
        return path

    def check(self, entries, known=()):
        return catalog.validate(entries, known, [self.user, self.system])

    def test_explicit_try_exec_hidden_override_and_dbus_activation(self):
        self.desktop("nested/tool", extra="TryExec=missing\n")
        self.desktop("override", root=self.system)
        self.desktop("override", root=self.user, extra="Hidden=true\n")
        self.desktop("dbus", extra="DBusActivatable=true\n")
        self.desktop("visible")
        result = self.check([{"id":"nested-tool", "command":["valid"]},
                             {"id":"override", "command":["valid"]},
                             {"id":"dbus", "command":["missing"]},
                             {"id":"visible", "command":["valid"]}])
        self.assertEqual(result["invalid"], {"nested-tool":"try-exec", "override":"hidden"})
        self.assertCountEqual(result["known"], ["nested-tool","override","dbus","visible"])

    def test_disappeared_file_precedence_and_unknown_exports(self):
        p = self.desktop("deleted")
        entries = [{"id":"deleted", "command":["valid"]}, {"id":"alien", "command":["provided-elsewhere"]}]
        initial = self.check(entries)
        self.assertEqual(initial["known"], ["deleted"])
        self.assertEqual(initial["invalid"], {})
        p.unlink()
        self.assertEqual(self.check(entries, initial["known"])["invalid"], {"deleted":"desktop-missing"})
        self.desktop("deleted", root=self.system)
        self.assertEqual(self.check(entries, initial["known"])["invalid"], {})

    def test_portproton_target_revalidated_only_for_known_wrapper(self):
        script = self.root / "PortProton/data/scripts/start.sh"
        script.parent.mkdir(parents=True)
        script.symlink_to("/usr/bin/true")
        game = self.root / "game dir/gta_sa.exe"
        game.parent.mkdir()
        self.desktop("game")
        self.desktop("steam")
        self.desktop("flatpak")
        self.desktop("other")
        self.desktop("wine")
        entries = [{"id":"game","command":["env",str(script),str(game)]},
                   {"id":"steam","command":["steam","steam://rungameid/1234",str(game)]},
                   {"id":"flatpak","command":["flatpak","run","org.Fixture",str(game)]},
                   {"id":"other","command":["env","sh","-c","wrapper",str(game)]},
                   {"id":"wine","command":["wine",str(game)]}]
        self.assertEqual(self.check(entries)["invalid"], {"game":"portproton-target-missing"})
        game.touch()
        self.assertEqual(self.check(entries)["invalid"], {})
        game.unlink()
        self.assertEqual(self.check(entries)["invalid"], {"game":"portproton-target-missing"})
        self.assertEqual(catalog.portproton_shortcut(["env","FLAG=x",str(script),str(game)]),(str(script),str(game)))
        script.unlink()
        self.assertEqual(self.check(entries)["invalid"], {"game":"portproton-wrapper-missing"})

    def test_missing_direct_command_and_regular_export_symlink(self):
        self.desktop("direct")
        source = self.root / "flatpak-export.desktop"
        source.write_text("[Desktop Entry]\nType=Application\nName=Fixture\nExec=flatpak run org.Example\n")
        (self.user/"export.desktop").symlink_to(source)
        result = self.check([{"id":"direct","command":[str(self.root/"missing-program")]},
                             {"id":"export","command":["flatpak","run","org.Example"]}])
        self.assertEqual(result["invalid"], {"direct":"exec-missing"})
        self.assertCountEqual(result["known"], ["direct","export"])

    def test_batch_cli_uses_stdin_and_never_mutates_desktop_files(self):
        desktop = self.desktop("unchanged", extra="TryExec=missing\n")
        before = desktop.read_bytes()
        result = subprocess.run([sys.executable,"-I","-B",str(TOOLS/"launcher_catalog.py")],
                                input=json.dumps({"entries":[{"id":"unchanged","command":["valid"]}],"known":[]})+"\n",
                                text=True,capture_output=True,check=True,timeout=3)
        self.assertEqual(json.loads(result.stdout)["invalid"], {"unchanged":"try-exec"})
        self.assertEqual(desktop.read_bytes(), before)
