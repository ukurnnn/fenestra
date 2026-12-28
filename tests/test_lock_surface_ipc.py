"""Exercise the full lock IPC and actual Wayland session-lock on a fresh Sway.

Only a temporary shell copy is instrumented. The test creates its own headless
compositor, runtime, fake PAM policy and user settings; it never touches the
host session or /etc/pam.d. Use FENESTRA_TEST_IPC=1 to opt in.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess as sp
import tempfile
import time
import unittest

import test_bar_edges_ipc as display

SHELL = Path(__file__).resolve().parents[1] / 'shell'


def replace_once(path, original, new):
    text = path.read_text()
    if text.count(original) != 1:
        raise AssertionError(f'Cannot instrument {path.name} safely')
    path.write_text(text.replace(original, new))


@unittest.skipUnless(os.getenv('FENESTRA_TEST_IPC') == '1', 'requires isolated Wayland and qs')
class LockSurfaceIpcTests(unittest.TestCase):
    def test_failed_lock_child_warns_after_valid_preflight(self):
        # Exercise the production preflight/Process/OSD flow, not authentication
        # or a live session. Both the PAM directory and child command are only
        # replaced in the disposable fixture, and no lock protocol is invoked.
        fixture = display.BarEdgesTests("runTest")
        self.addCleanup(fixture.doCleanups)
        fixture.setUp()
        fixture.use_fixture_stream()
        shell = Path(fixture.shell).parent
        home = Path(fixture.env["HOME"])
        services = home / "pam"
        services.mkdir()
        (services / "quickshell").write_text("auth required pam_unix.so\n")
        (shell / "language.json").write_text('{"language":"en"}')
        replace_once(shell / "tools/lock_pam.py", "DEFAULT_DIR = Path('/etc/pam.d')",
                     f"DEFAULT_DIR = Path({str(services)!r})")
        code_file = home / "child-exit-code"
        events = home / "child-exits"
        child = shell / "tools/fixture-lock.py"
        child.write_text("from pathlib import Path\n"
                         f"code = int(Path({str(code_file)!r}).read_text())\n"
                         f"with Path({str(events)!r}).open('a') as out: print(code, file=out)\n"
                         "raise SystemExit(code)\n")
        replace_once(shell / "shell.qml", '["qs", "-p", rootShell.lockScreenPath]',
                     '["python3", "-B", rootShell.repoDir + "/tools/fixture-lock.py"]')
        display.inject(shell / "shell.qml", "    id: rootShell\n", '''
    IpcHandler {
        target: "lockchildqa"
        function quiet(): void { NotificationService.setManualDnd(true) }
        function state(): string {
            const alerts = NotificationService.history.filter(n => n.summary === "Screen lock could not be confirmed")
            return JSON.stringify({busy:lockPreflight.running || lockScreenProc.running,
                kind:osd.kind, title:osd.title, showing:osd.showing,
                alerts:alerts.map(n => ({body:n.body, urgency:n.urgency}))})
        }
    }
''')
        def state():
            return json.loads(fixture.call("state", target="lockchildqa"))
        def recorded():
            return events.read_text().splitlines() if events.exists() else []
        with fixture.shell_session():
            fixture.call("quiet", target="lockchildqa")
            # A successful exit must not produce either a failure or a success
            # claim about the compositor's lock state.
            code_file.write_text("0")
            fixture.call("lock", target="lock")
            normal = display.until(state, lambda s: recorded() == ["0"] and not s["busy"],
                                   "normal lock child exited")
            self.assertNotEqual(normal["kind"], "lock-error", normal)
            self.assertEqual(normal["alerts"], [])
            code_file.write_text("7")
            fixture.call("lock", target="lock")
            failed = display.until(state, lambda s: recorded() == ["0", "7"] and not s["busy"]
                                   and s["kind"] == "lock-error" and s["showing"],
                                   "failed lock child visibly reported even in DND")
            self.assertEqual(failed["title"], "Screen lock could not be confirmed")
            self.assertEqual(len(failed["alerts"]), 1)
            self.assertEqual(failed["alerts"][0]["urgency"], 2)
            self.assertIn("The lock process exited with an error", failed["alerts"][0]["body"])

    def test_preflight_then_real_secure_lock_wrong_and_right(self):
        if os.getuid() == 0 or any(not shutil.which(c) for c in ('sway', 'qs', 'wtype')):
            self.skipTest('requires unprivileged user, headless Sway, Quickshell and wtype')
        if not any(Path('/usr/lib').glob('**/security/pam_exec.so')):
            self.skipTest('requires Linux pam_exec module')
        with tempfile.TemporaryDirectory(prefix='fenestra-lock-surface-') as tmp:
            root = Path(tmp)
            runtime = root / 'runtime'
            runtime.mkdir(mode=0o700)
            shell = shutil.copytree(SHELL, root / 'config/quickshell')
            (shell / 'language.json').write_text('{"language":"en"}')
            services = root / 'pam'
            services.mkdir()
            policy = services / 'quickshell'
            policy.write_text("sudo tee /etc/pam.d/quickshell << 'EOF'\nauth required pam_unix.so\nEOF\n")
            sleep_pipe = root / 'logind'
            os.mkfifo(sleep_pipe)
            release = root / 'release'
            verifier = root / 'verify'
            events = root / 'events'
            verifier.write_text('#!/usr/bin/env python3\nimport sys, os, pwd\n'
                'assert os.environ["PAM_USER"] == pwd.getpwuid(os.getuid()).pw_name\n'
                "ok = sys.stdin.buffer.read().rstrip(b'\\0') == b'fixture-expected'\n"
                f'with open({str(events)!r}, "a") as out: print("right" if ok else "wrong", file=out)\n'
                f'if ok and not os.path.exists({str(release)!r}):\n'
                '    import time\n'
                '    for _ in range(500):\n'
                f'        if os.path.exists({str(release)!r}): break\n'
                '        time.sleep(.01)\n'
                'raise SystemExit(0 if ok else 1)\n')
            verifier.chmod(0o700)
            # Both paths changed in this copied test config ONLY. The production
            # shell always consults /etc/pam.d; the test never accesses it.
            replace_once(shell / 'tools/lock_pam.py', "DEFAULT_DIR = Path('/etc/pam.d')",
                         f'DEFAULT_DIR = Path({str(services)!r})')
            replace_once(shell / 'lock/LockAuth.qml', 'property string configDirectory: "/etc/pam.d"',
                         'property string configDirectory: ' + json.dumps(str(services)))
            # Read-only test IPC exposes just compositor confirmation and feedback
            # state. It has no password access and cannot approve authentication.
            replace_once(shell / 'shell.qml', '    id: rootShell\n', '''    id: rootShell
    // A real, focused client underneath the lock. Count events only.
    Window {
        visible: true
        width: 320; height: 160
        Item {
            id: sentinel
            focus: true
            property int keys: 0
            Keys.onPressed: event => { ++keys; event.accepted = true }
        }
    }
    IpcHandler {
        target: "lockqa"
        function keys(): string { return JSON.stringify(sentinel.keys) }
        function feedback(): string {
            return JSON.stringify({kind: osd.kind, title: osd.title, level: osd.hasLevel, percent: osd.levelFeedback})
        }
    }
''')
            replace_once(shell / 'LockScreen.qml', '    id: root\n', '''    id: root
    IpcHandler {
        target: "lockqa"
        function state(): string {
            return JSON.stringify({secure: lock.secure, locked: lock.locked, busy: root.authenticating, sleeping: root.sleeping, error: root.errorText})
        }
    }
''')
            # No real network requests or desktop services during the test.
            commands = root / 'bin'
            commands.mkdir()
            (commands / 'curl').write_text('#!/bin/sh\nexit 1\n')
            (commands / 'curl').chmod(0o700)
            (commands / 'gdbus').write_text(f'#!/bin/sh\nexec cat "{sleep_pipe}"\n')
            (commands / 'gdbus').chmod(0o700)
            env = dict(os.environ, HOME=tmp, USER='intentionally-not-a-real-user',
                       XDG_RUNTIME_DIR=str(runtime), XDG_CONFIG_HOME=str(root / 'config'),
                       XDG_DATA_HOME=str(root / 'data'), XDG_STATE_HOME=str(root / 'state'),
                       XDG_CACHE_HOME=str(root / 'cache'), XDG_CURRENT_DESKTOP='sway',
                       QT_QPA_PLATFORM='wayland', QT_QUICK_BACKEND='software', QS_DISABLE_CRASH_HANDLER='1',
                       PATH=str(commands) + os.pathsep + os.environ['PATH'], LANG='C.UTF-8',
                       FENESTRA_NO_EXTENSIONS='1', FENESTRA_NO_AUTOMATION='1', FENESTRA_NO_SHELL_UPDATE_CHECK='1',
                       FENESTRA_NIRI_GLASS='0', DBUS_SESSION_BUS_ADDRESS='unix:path=' + tmp + '/no-bus',
                       DBUS_SYSTEM_BUS_ADDRESS='unix:path=' + tmp + '/no-system-bus')
            for k in ('DISPLAY', 'WAYLAND_DISPLAY', 'WAYLAND_SOCKET', 'SWAYSOCK', 'NIRI_SOCKET',
                      'HYPRLAND_INSTANCE_SIGNATURE', 'QS_CONFIG_NAME', 'QS_CONFIG_PATH', 'QS_MANIFEST',
                      'QT_SCALE_FACTOR', 'QT_SCREEN_SCALE_FACTORS'):
                env.pop(k, None)
            sway_config = root / 'sway.conf'
            sway_config.write_text('output HEADLESS-1 resolution 1600x900\nseat seat0 fallback true\n'
                                   'focus_follows_mouse no\nxwayland disable\n')
            swayenv = dict(env, WLR_BACKENDS='headless', WLR_RENDERER='pixman', WLR_HEADLESS_OUTPUTS='1',
                           WLR_LIBINPUT_NO_DEVICES='1')
            swaylog = root / 'sway.log'; qslog = root / 'qs.log'
            main = None
            with swaylog.open('w') as swayout, qslog.open('w') as qsout, \
                    os.fdopen(os.open(sleep_pipe, os.O_RDWR), 'w', buffering=1) as logind:
                sway = sp.Popen(['sway', '-c', sway_config], env=swayenv, cwd=root,
                                stdout=swayout, stderr=sp.STDOUT)
                try:
                    def until(probe, good, timeout=8):
                        end = time.monotonic() + timeout
                        last = None
                        while time.monotonic() < end:
                            last = probe()
                            if good(last):
                                return last
                            if sway.poll() is not None or (main and main.poll() is not None):
                                break
                            time.sleep(.06)
                        self.fail(f'Lock test timed out: last={last!r}\n{swaylog.read_text()[-1500:]}\n{qslog.read_text()[-2500:]}')

                    def endpoints():
                        return ([p for p in runtime.glob('wayland-*') if p.is_socket()],
                                [p for p in runtime.glob('sway-ipc*.sock') if p.is_socket()])

                    displays, sockets = until(endpoints, lambda seen: len(seen[0]) == len(seen[1]) == 1)
                    env['WAYLAND_DISPLAY'] = displays[0].name
                    env['SWAYSOCK'] = str(sockets[0])
                    # No host socket path is ever passed to a real input tool.
                    self.assertEqual(displays[0].parent, runtime)
                    self.assertEqual(sockets[0].parent, runtime)
                    main = sp.Popen(['qs', '-p', shell / 'shell.qml'], env=env, cwd=root,
                                    stdout=qsout, stderr=sp.STDOUT)
                    lockfile = shell / 'LockScreen.qml'

                    def call(path, *args):
                        return sp.run(['qs', 'ipc', '-p', path, 'call', *args], env=env, cwd=root,
                                      capture_output=True, text=True, timeout=4)

                    def state(path, method):
                        out = call(path, 'lockqa', method)
                        try:
                            return json.loads(out.stdout)
                        except (ValueError, TypeError):
                            return None

                    def recorded():
                        return events.read_text().splitlines() if events.exists() else []

                    def input_password(text):
                        sp.run(['wtype', '-s', '180', text, '-k', 'Return'], env=env, cwd=root,
                               timeout=5, check=True)

                    until(lambda: state(shell, 'feedback'), lambda s: s is not None, 15)
                    self.assertEqual(call(shell, 'lock', 'lock').returncode, 0)
                    feedback = until(lambda: state(shell, 'feedback'), lambda s: s and s['kind'] == 'lock-error')
                    self.assertEqual(feedback['title'], 'Screen is NOT locked')
                    self.assertFalse(feedback['level'] or feedback['percent'])
                    self.assertIsNone(state(lockfile, 'state'))
                    self.assertEqual(recorded(), [])
                    input_password('baseline')
                    before = until(lambda: state(shell, 'keys'), lambda n: n and n > 0)

                    def suspend(preparing):
                        flag = 'true' if preparing else 'false'
                        print(f'/org/freedesktop/login1: org.freedesktop.login1.Manager.PrepareForSleep ({flag},)', file=logind)
                        until(lambda: state(lockfile, 'state'), lambda s: s and s['sleeping'] == preparing and s['secure'])

                    policy.write_text(f'auth [success=done default=ignore] pam_exec.so expose_authtok {verifier}\n'
                                      'auth required pam_deny.so\n')
                    self.assertEqual(call(shell, 'lock', 'lock').returncode, 0)
                    until(lambda: state(lockfile, 'state'), lambda s: s and s['secure'] and s['locked'])
                    input_password('fixture-wrong')
                    until(recorded, lambda e: e == ['wrong'])
                    denied = until(lambda: state(lockfile, 'state'), lambda s: s and not s['busy'] and s['error'])
                    self.assertTrue(denied['locked'] and denied['secure'])
                    self.assertEqual(denied['error'], 'Password rejected by PAM policy')
                    input_password('fixture-expected')
                    until(recorded, lambda e: e == ['wrong', 'right'])
                    # Even a correct response in flight must expire across sleep.
                    suspend(True)
                    input_password('ignored-while-asleep')
                    suspend(False)
                    release.touch()
                    until(lambda: state(lockfile, 'state'), lambda s: s and s['secure'] and not s['busy'])
                    self.assertEqual(state(shell, 'keys'), before)
                    sp.run(['wtype', '-s', '180', 'discard-me'], env=env, check=True, timeout=5)
                    suspend(True)
                    suspend(False)
                    input_password('fixture-expected')
                    until(recorded, lambda e: e == ['wrong', 'right', 'right'])
                    until(lambda: state(lockfile, 'state'), lambda s: s is None)
                    self.assertEqual(state(shell, 'keys'), before)
                    self.assertIsNotNone(state(shell, 'feedback'))
                finally:
                    # This compositor is disposable even when a test fails
                    # while locked. Never signal or kill any other instance.
                    for process in (main, sway):
                        if process and process.poll() is None:
                            process.terminate()
                            try:
                                process.wait(timeout=5)
                            except sp.TimeoutExpired:
                                process.kill(); process.wait()
