"""Pacman page through the real Control Center; only disposable package tools run."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest


SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class PacmanIpcTests(unittest.TestCase):
    def test_check_display_and_explicit_upgrade(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(SHELL, config / "quickshell")
            # Exercise the production router and its focused action dispatcher. Only this
            # test entry point exposes service state and controls to the test process.
            (shell / "shell.qml").write_text("""
import QtQuick
import Quickshell
import Quickshell.Io
import "."
ShellRoot {
    ControlCenter { id: center }
    IpcHandler {
        target: "testpacman"
        function open(): void { center.openPage("updates") }
        function activate(index: int): void {
            center.navZone = "content"
            center.contentFocusIndex = index
            center.activateFocused()
        }
        function state(): string {
            const p = center.activePage
            const row = p && p.count > 0 ? p.itemAtIndex(0) : null
            const button = p?.headerItem?.checkButton
            const buttonY = button ? button.mapToItem(p, 0, 0).y : -1
            const last = p && p.count > 0 ? p.itemAtIndex(p.count - 1) : null
            const lastY = last ? last.mapToItem(p, 0, 0).y : -1
            return JSON.stringify({ page: center.currentPage, loaded: !!p && !!p.headerItem,
                actionVisible: !!button && buttonY >= -1 && buttonY + button.height <= p.height + 1,
                lastVisible: !!last && lastY >= -1 && lastY + last.height <= p.height + 1,
                source: UpdatesService.source, error: UpdatesService.errorKind, busy: UpdatesService.checking,
                stamp: UpdatesService.lastCheck, count: UpdatesService.count, packages: UpdatesService.packages,
                nav: center.gridNavigation?.count ?? 0, entries: UpdatesService.entries,
                shown: row ? [row.Accessible.name, row.Accessible.description] : [] })
        }
    }
}
""")
            binary = home / "bin"
            binary.mkdir()
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config),
                       XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                       XDG_DATA_HOME=str(home / ".local/share"), PATH=str(binary), NO_COLOR="1")
            for key in ("QS_CONFIG_NAME", "QS_CONFIG_PATH", "QS_MANIFEST"):
                env.pop(key, None)
            qs = shutil.which("qs")
            self.assertIsNotNone(qs)

            def tool(name, script):
                path = binary / name
                path.write_text("#!/bin/sh\n" + script)
                path.chmod(0o755)
                return path

            def answer(code, out="", err=""):
                for name, value in (("code", str(code)), ("out", out), ("err", err)):
                    (home / name).write_text(value)

            stub = ('printf "%s\\n" "$*" >> "$HOME/queries"\n'
                    '/bin/cat "$HOME/out"; /bin/cat "$HOME/err" >&2; exit "$(/bin/cat "$HOME/code")"\n')
            fresh = tool("checkupdates", stub)
            local = tool("pacman", stub)
            tool("sudo", 'printf "%s\\n" "$*" >> "$HOME/sudo-log"\n')
            tool("xdg-terminal-exec", 'printf "%s\\0" "$@" > "$HOME/terminal-args"\n')

            def call(*args, check=True):
                result = subprocess.run([qs, "ipc", "call", "testpacman", *args], env=env, cwd=home,
                                        capture_output=True, text=True, timeout=5)
                if check:
                    self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
                return result.stdout.strip()

            def until(read, ok):
                stop = time.monotonic() + 10
                while time.monotonic() < stop:
                    value = read()
                    if ok(value):
                        return value
                    if proc.poll() is not None:
                        break
                    time.sleep(.05)
                self.fail("Timed out waiting for state; observed: %s" % value)

            def wait(**expected):
                return until(lambda: json.loads(call("state")),
                             lambda s: not s["busy"] and all(s[k] == v for k, v in expected.items()))

            def check(code, out="", err="", **expected):
                answer(code, out, err)
                call("activate", "0")
                return wait(**expected)

            first = "linux 2:6.11.3-1 -> 2:6.12-2"
            answer(0, first + "\nfoo-bar 1.0_rc1-2 -> 1.0+git-1\n")
            with (home / "shell.log").open("w+") as log:
                proc = subprocess.Popen([qs], env=env, cwd=home, stdout=log, stderr=log)
                try:
                    until(lambda: call("open", check=False),
                          lambda _: call("state", check=False).startswith("{"))
                    call("open")
                    state = wait(page="updates", loaded=True, count=2, source="checkupdates",
                                 nav=4, shown=["linux", "2:6.11.3-1  →  2:6.12-2"])
                    self.assertEqual(state["packages"][0], first)
                    self.assertEqual(state["entries"][1], dict(name="foo-bar", installed="1.0_rc1-2", available="1.0+git-1"))
                    # Read failures, malformed output, or partial diagnostics preserve the good list.
                    for code, out, err, error in ((1, "", "sync failed", "check"),
                                                   (0, "package data truncated", "", "format"),
                                                   (2, "", "could not read database", "check")):
                        self.assertEqual(check(code, out, err, error=error, count=2)["stamp"], state["stamp"])
                    many = [f"pkg{i} 1 -> 2" for i in range(160)]
                    check(0, "\n".join(many), error="", count=160, nav=162)
                    call("activate", "161")
                    wait(lastVisible=True)
                    # Navigating back to the first group must reveal its controls.
                    call("activate", "0")
                    wait(actionVisible=True)
                    check(2, error="", count=0, source="checkupdates", nav=2, actionVisible=True)
                    fresh.unlink()
                    check(0, first + "\nkeep-me 1 -> 2 [ignored]\n", error="", count=1, source="pacman")
                    check(1, error="", count=0, source="pacman")
                    calls = (home / "queries").read_text().splitlines()
                    self.assertEqual(set(calls), {"--nocolor", "-Qu --color never"})
                    self.assertFalse((home / "terminal-args").exists())
                    self.assertFalse((home / "sudo-log").exists())
                    # The upgrade action invokes our fake terminal, not a real package manager.
                    call("activate", "1")
                    args_file = home / "terminal-args"
                    until(lambda: args_file.exists() and args_file.stat().st_size > 0, bool)
                    args = args_file.read_bytes().decode().rstrip("\0").split("\0")
                    for response in ("n\n", "y\n\n"):
                        subprocess.run(args, input=response, env=env, cwd=home, text=True,
                                       capture_output=True, timeout=3, check=True)
                        if response.startswith("n"):
                            self.assertFalse((home / "sudo-log").exists())
                    self.assertEqual((home / "sudo-log").read_text().splitlines(), ["pacman -Syu"])
                    local.unlink()
                    check(127, error="missing", count=0)
                    log.seek(0)
                    text = log.read()
                    self.assertNotRegex(text, r"(?:TypeError|ReferenceError|Binding loop).*CCUpdatesPage|CCUpdatesPage[^\n]*(?:TypeError|ReferenceError|Binding loop)")
                except Exception:
                    log.seek(0)
                    print(log.read()[-6000:])
                    raise
                finally:
                    proc.terminate()
                    try:
                        proc.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait()


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
