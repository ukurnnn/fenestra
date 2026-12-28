"""Applied compositor modes only. No desktop socket or privileged directories."""
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

TOOLS = Path(__file__).resolve().parents[1] / "shell/tools"
spec = importlib.util.spec_from_file_location("greeter_displays", TOOLS / "greeter_displays.py")
displays = importlib.util.module_from_spec(spec)
spec.loader.exec_module(displays)


def monitor(**overrides):
    return dict(dict(name="DP-7", width=1920, height=1080, millihertz=164998, scale=1.25, transform=1), **overrides)


class DisplaySharing(unittest.TestCase):
    def test_exact_niri_mode_and_transform(self):
        data = {"DP-7": dict(modes=[dict(width=1920, height=1080, refresh_rate=hz) for hz in (60000, 164998)],
                             current_mode=1, logical=dict(scale=1.25, transform="90", x=-400, y=0),
                             serial="private")}
        rows = displays.snapshot("niri", data)
        self.assertEqual(rows, [monitor()])
        for host in ("niri", "hyprland"):
            config = next(displays.render(host, rows))
            self.assertIn("1920x1080@164.998", config)
            self.assertIn("1.25", config)
            self.assertNotIn("private", config)
            self.assertIn('transform "90"' if host == "niri" else "transform = 1", config)
        for index in (-1, None, False, 2):
            data["DP-7"]["current_mode"] = index
            self.assertIsNone(displays.snapshot("niri", data))
        data["DP-7"].update(current_mode=0, is_custom_mode=True)
        self.assertIsNone(displays.snapshot("niri", data))

    def test_hyprland_hotplug_does_not_disable_or_reposition_remaining_output(self):
        internal = dict(name="eDP-1", width=2560, height=1600, refreshRate=120, transform=0, scale=1.5)
        external = dict(name="HDMI-A-2", width=1920, height=1080, refreshRate=164.99799, transform=3, scale=1)
        rows = displays.snapshot("hyprland", [internal, external])
        self.assertEqual(len(rows), 2)
        self.assertEqual(rows[0]["millihertz"], 164998)
        remaining = displays.snapshot("hyprland", [internal, dict(external, disabled=True)])
        self.assertEqual(remaining, displays.snapshot("hyprland", [internal]))
        self.assertEqual(len(remaining), 1)
        config = next(displays.render("niri", remaining))
        self.assertIn("2560x1600@120.000", config)
        self.assertNotRegex(config, "off|HDMI|position")

    def test_reject_entire_untrusted_snapshot(self):
        for bad in [None, [], {}, [monitor()] * 17, [monitor(), monitor(name="dp-7")],
                    *[[monitor(**change)] for change in (
                        dict(name='DP-1" { off; }'), dict(name="*"), dict(name="all"), dict(name="a\nb"),
                        dict(width=32000), dict(transform=-1), dict(scale=float("nan")), dict(scale=4),
                        dict(scale=True), dict(millihertz=0), dict(millihertz="60"), dict(extra="exec"))]]:
            for host in ("niri", "hyprland"):
                self.assertEqual(list(displays.render(host, bad)), [])

    @unittest.skipUnless(shutil.which("niri"), "requires niri validate")
    def test_generated_kdl(self):
        rows = [monitor(name=f"DP-{i}", transform=i) for i in range(8)]
        with tempfile.TemporaryDirectory() as tmp:
            config = Path(tmp) / "login.kdl"
            config.write_text("\n".join(displays.render("niri", rows)))
            subprocess.run(["niri", "validate", "-c", config], check=True, capture_output=True, env={"HOME": tmp})

    def stage(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        home = Path(temp.name)
        (home / "shared").mkdir(mode=0o755)
        # Emulate only the parent ownership boundary in the test copy.
        helper = (TOOLS / "greeter-palette.py").read_text().replace(
            "root_uid=0", "root_uid=os.geteuid()+1").replace("info.st_uid != root_uid", "info.st_uid != os.geteuid()")
        (home / "palette.py").write_text(helper)
        for source in (TOOLS / "greeter_displays.py", TOOLS.parents[1] / "greeter/launch.sh"):
            (home / source.name).write_text(source.read_text().replace("/var/lib/fenestra-greeter-displays", str(home)))
        shutil.copyfile(TOOLS / "hypr_ipc.py", home / "hypr_ipc.py")
        return home

    def test_published_mode_reaches_temporary_host_configs(self):
        home = self.stage()
        for name in ("python3", "mktemp", "rm", "bash", "cat"):
            (home / name).symlink_to(shutil.which(name))
        def stub(name, script):
            path = home / name
            path.write_text("#!/bin/sh\n" + script + "\n")
            path.chmod(0o700)

        env = dict(HOME=str(home), TMPDIR=str(home), PATH=str(home), XDG_CURRENT_DESKTOP="niri",
                   NIRI_SOCKET=str(home / "mock.sock"), GREETD_SOCK=str(home / "unavailable"))
        raw = {"DP-7": dict(current_mode=0, modes=[dict(width=1920, height=1080, refresh_rate=164998)],
                            logical=dict(scale=1.25, transform="90"), serial="private")}
        stub("niri", f"""if [ "$*" = "msg -j outputs" ]; then
            echo '{json.dumps(raw)}'
        else
            cat "$2"
        fi""")
        stub("Hyprland", 'cat "$2"')
        stub("hyprctl", "exit 1")
        stub("qs", "exit 1")
        subprocess.run(["python3", "-I", "-B", "-S", home / "palette.py", "publish-displays", "--require"],
                       env=env, check=True)
        self.assertEqual(json.loads((home / "shared/outputs.json").read_text()), [monitor()])
        for host in ("niri", "hyprland"):
            config = subprocess.check_output(["bash", home / "launch.sh"], text=True,
                                             env=dict(env, GREETER_COMPOSITOR=host))
            self.assertIn(next(displays.render(host, [monitor()])), config)
            self.assertNotIn("private", config)
        self.assertFalse(list(home.glob("*.kdl")) + list(home.glob("*.lua")))

    def test_login_read_does_not_follow_links_or_import_user_config(self):
        home = self.stage()
        path = home / "shared" / displays.FILE
        path.write_text(json.dumps([monitor()]))

        def read():
            return subprocess.check_output(["python3", "-I", "-B", "-S", home / "palette.py", "outputs", "niri"],
                                           env={"HOME": str(home)}, text=True)
        self.assertIn("164.998", read())
        path.chmod(0o666)
        self.assertEqual(read(), "")
        path.rename(home / "outside")
        path.symlink_to(home / "outside")
        self.assertEqual(read(), "")
