"""Existing Display controls ultimately write the user's last requested brightness."""
import json
import os
from pathlib import Path
import time
import unittest

import test_bar_edges_ipc as display

HOOK = """
    IpcHandler {
        target: "rapidbrightnessqa"
        function status(): string {
            return JSON.stringify([BrightnessService.devicePath, BrightnessService.percent])
        }
        function pollDevice(): void { BrightnessService.refreshCurrent() }
        function clickTiles(burst: bool): bool {
            const grid = controlCenter.activePage?.gridNavigation?.groups[0]
            if (!grid || grid.count !== 5) return false
            // The same handlers used by the 25%, 50%, 75% and 100% tiles.
            for (const i of (burst ? [2, 3, 4] : [1])) grid.itemAt(i).clicked()
            return true
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class RapidBrightnessTests(unittest.TestCase):
    def fixture(self):
        shell = display.BarEdgesTests("runTest")
        self.addCleanup(shell.doCleanups)
        shell.setUp()
        display.inject(Path(shell.shell), "    id: rootShell\n", HOOK)
        home = Path(shell.env["HOME"])
        backlight = home / "sysfs"
        backlight.mkdir()
        # Even if the test fails, detection can never select a real sysfs backlight.
        service = Path(shell.shell).parent / "BrightnessService.qml"
        source = service.read_text()
        self.assertIn("/sys/class/backlight", source)
        service.write_text(source.replace("/sys/class/backlight", str(backlight)))
        return shell, home, backlight

    def test_external_sysfs_samples_do_not_spawn_a_reader(self):
        shell, home, backlight = self.fixture()
        device = backlight / "test-light"
        device.mkdir()
        value = device / "brightness"
        value.write_text("20\n")
        (device / "max_brightness").write_text("100\n")
        # Count only the brightness readers, not the one-time discovery or unrelated shell work.
        for program, condition in (
            ("bash", 'case "$2" in *"/brightness"*) log ;; esac'),
            ("cat", 'test "$1" != "$HOME/sysfs/test-light/brightness" || log'),
        ):
            stub = home / "bin" / program
            stub.write_text(f"""#!/bin/sh
log() {{ test ! -f "$HOME/measure" || echo "{program}" >> "$HOME/readers"; }}
{condition}
exec /usr/bin/{program} "$@"
""")
            stub.chmod(0o755)

        def state():
            return json.loads(shell.call("status", target="rapidbrightnessqa"))
        with shell.shell_session():
            shell.call("open", "display", target="controlcenter")
            display.until(state, lambda s: s == [str(device), 20], "private backlight ready")
            display.until(lambda: shell.call("pageReady", "display"), lambda s: s == "true", "display page")
            (home / "measure").touch()
            # No manual refresh; observe three successive *real* 1.5 s timer ticks.
            for number in (26, 53, 78):
                value.write_text(f"{number}\n")
                display.until(state, lambda s: s[1] == number, f"external change to {number}", timeout=3.0)
            readers = home / "readers"
            self.assertEqual(readers.read_text().splitlines() if readers.exists() else [], [],
                             "sysfs samples should not execute bash or cat")

    def test_last_display_setting_survives_slow_backend_and_refresh(self):
        shell, home, _ = self.fixture()
        # The real detector selects this synthetic brightnessctl device from the empty
        # sysfs tree. Gate external reads/writes at the actual backend, not a GUI timer.
        value = home / "brightness"
        value.write_text("20\n")
        cli = home / "bin/brightnessctl"
        cli.write_text("""#!/bin/sh
if test "$1" = "-m"; then
    v=$(cat "$HOME/brightness")
    if test "$2" = "-d" && test -f "$HOME/hold-read" && ! test -f "$HOME/read-started"; then
        printf '%s\\n' "$v" > "$HOME/read-started"
        while ! test -f "$HOME/read-release"; do sleep .025; done
    fi
    printf 'test-light,backlight,%s,%s%%,100\\n' "$v" "$v"
elif test "$1" = "-d" && test "$3" = "-q" && test "$4" = s; then
    echo 1 >> "$HOME/write-starts"
    while ! test -f "$HOME/release"; do sleep .025; done
    echo "${5%%%}" > "$HOME/brightness"
else
    exit 1
fi
""")
        cli.chmod(0o755)
        self.addCleanup((home / "release").touch)
        self.addCleanup((home / "read-release").touch)

        def call(*args):
            return shell.call(*args, target="rapidbrightnessqa")
        def state():
            return json.loads(call("status"))
        with shell.shell_session():
            shell.call("open", "display", target="controlcenter")
            display.until(state, lambda s: s == ["", 20], "private backlight ready")
            display.until(lambda: shell.call("pageReady", "display"), lambda s: s == "true", "display page")
            (home / "hold-read").touch()
            call("pollDevice")
            display.until(lambda: (home / "read-started").exists(), bool, "old hardware sample captured")
            self.assertEqual(call("clickTiles", "false"), "true")
            display.until(lambda: (home / "write-starts").exists(), bool, "first write blocked")
            self.assertEqual(call("clickTiles", "true"), "true")
            self.assertEqual(state()[1], 100, "latest selection was not shown")
            (home / "read-release").touch()
            # A normal refresh completing while the hardware is slow must not
            # snap the slider/OSD back to the old value.
            until = time.monotonic() + 1.80
            while time.monotonic() < until:
                self.assertEqual(state()[1], 100, "stale poll overrode the pending selection")
                time.sleep(.06)
            (home / "release").touch()
            display.until(lambda: value.read_text().strip(), lambda s: s == "100", "hardware value after burst", timeout=3)
            display.until(state, lambda s: s == ["", 100], "matching UI after readback")
            self.assertEqual((home / "write-starts").read_text().splitlines(), ["1", "1"],
                             "intermediate drag positions were submitted to the hardware")


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
