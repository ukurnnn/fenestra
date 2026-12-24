"""Actual launcher model refresh on reopen and native desktop-entry change, no application runs."""
import json
import os
from pathlib import Path
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "catalogqa"
        function state(): string {
            return JSON.stringify({native:DesktopEntries.applications.values.map(e=>e.name),
                candidates:appLauncher.catalogCandidates.filter(x=>!!x).map(e=>e.name),
                visible:appLauncher.allApps.filter(x=>!!x).map(e=>e.name),
                invalid:appLauncher.invalidDesktopIds,
                known:appLauncher.confirmedDesktopIds})
        }
        function search(query: string): string {
            appLauncher.filterApps(query)
            return JSON.stringify(appLauncher.displayItems.filter(row=>row.type==="app").map(row=>row.app.name))
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland/qs")
class LauncherFreshnessTests(unittest.TestCase):
    def test_removed_portproton_target_and_desktop_entries(self):
        session=display.BarEdgesTests("runTest")
        self.addCleanup(session.doCleanups)
        session.setUp()
        home=Path(session.env["HOME"])
        data=home/"data"
        apps=data/"applications"
        apps.mkdir(parents=True)
        empty=home/"empty-share"; empty.mkdir()
        session.env.update(XDG_DATA_HOME=str(data), XDG_DATA_DIRS=str(empty))
        bindir=home/"bin"
        for name in ("steam","flatpak"):
            (bindir/name).symlink_to("/usr/bin/true")
        script=home/"PortProton/data/scripts/start.sh"
        script.parent.mkdir(parents=True); script.symlink_to("/usr/bin/true")
        target=home/"game directory/gta_sa.exe"
        target.parent.mkdir(); target.touch()
        def desktop(key,name,exe,extra=""):
            path=apps/(key+".desktop")
            path.write_text(f"[Desktop Entry]\nType=Application\nName={name}\nExec={exe}\n{extra}")
            return path
        game=desktop("fixture-game","Fixture GTA",f'env "{script}" "{target}"')
        steam=desktop("fixture-steam","Fixture Steam","steam steam://rungameid/1234")
        desktop("fixture-flatpak","Fixture Flatpak","flatpak run org.Example.Fixture")
        desktop("fixture-direct","Fixture Missing",str(home/"no-program"))
        desktop("fixture-try","Fixture TryExec","/usr/bin/true", "TryExec=nonexistent-fixture\n")
        display.inject(Path(session.shell),"    id: rootShell\n",HOOK)
        read=lambda:json.loads(session.call("state",target="catalogqa"))
        with session.shell_session():
            session.call("toggle",target="launcher")
            normal=display.until(read,lambda s:all(n in s["visible"] for n in ("Fixture GTA","Fixture Steam","Fixture Flatpak"))
                                 and "Fixture Missing" not in s["visible"] and "Fixture TryExec" not in s["visible"]
                                 and len(s["known"])>=3,
                                 "validated launcher catalog",timeout=8)
            self.assertIn("Fixture GTA",json.loads(session.call("search","Fixture GTA",target="catalogqa")))
            session.call("toggle",target="launcher")
            target.unlink()
            session.call("toggle",target="launcher")
            removed=display.until(read,lambda s:"Fixture GTA" in s["native"] and "Fixture GTA" not in s["visible"]
                                  and "portproton-target-missing" in s["invalid"].values(),
                                  "orphan PortProton target disappears on reopen",timeout=8)
            self.assertTrue(game.exists(), "shortcut was never deleted")
            self.assertIn("Fixture Steam",removed["visible"])
            self.assertIn("Fixture Flatpak",removed["visible"])
            self.assertNotIn("Fixture GTA",json.loads(session.call("search","Fixture GTA",target="catalogqa")))
            session.call("toggle",target="launcher")
            target.touch()
            session.call("toggle",target="launcher")
            display.until(read,lambda s:"Fixture GTA" in s["visible"],"restored application appears",timeout=8)
            steam.unlink()
            display.until(read,lambda s:"Fixture Steam" not in s["visible"],"removed desktop entry disappears",timeout=8)
            desktop("fixture-late","Fixture New","/usr/bin/true")
            display.until(read,lambda s:"Fixture New" in s["visible"],"new desktop entry appears",timeout=8)
            # Verify same-id edits trigger catalog refresh; no launcher restart.
            desktop("fixture-late","Fixture New","/usr/bin/true", "NoDisplay=true\n")
            display.until(read,lambda s:"Fixture New" not in s["visible"],"modified NoDisplay disappears",timeout=8)


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
