"""Real Quickshell/PAM conversation, no compositor lock or real credentials.

The isolated service checks only a fabricated password via pam_exec; no user
account, system service, /etc file, credential or lock is read or changed.
"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SHELL = Path(__file__).resolve().parents[1] / 'shell'


@unittest.skipUnless(shutil.which('qs'), 'requires Quickshell')
class LockAuthIpcTests(unittest.TestCase):
    def test_real_pam_wrong_then_right_password_and_policy_error(self):
        if not any(Path('/usr/lib').glob('**/security/pam_exec.so')):
            self.skipTest('requires Linux pam_exec module')
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            shell = shutil.copytree(SHELL, root / 'config/quickshell')
            services = root / 'pam'
            services.mkdir()
            verifier = root / 'check-fixture-password'
            verifier.write_text('#!/usr/bin/env python3\nimport sys, os, pwd\n'
                'assert os.environ["PAM_USER"] == pwd.getpwuid(os.getuid()).pw_name\n'
                "raise SystemExit(0 if sys.stdin.buffer.read().rstrip(b'\\0') == b'fixture-expected' else 1)\n")
            verifier.chmod(0o700)
            (services / 'quickshell').write_text(
                f'auth [success=done default=ignore] pam_exec.so expose_authtok {verifier}\n'
                'auth required pam_deny.so\n')
            invalid_services = root / 'bad-pam'
            invalid_services.mkdir()
            (invalid_services / 'quickshell').write_text('auth required pam_deny.so\n')
            entry = shell / 'lock-auth-fixture.qml'
            entry.write_text('''import QtQuick
import Quickshell
import "lock" as LockVisual
import "."
ShellRoot {
    id: root
    Component.onCompleted: I18n.language = "en"
    property int step: 0
    property int unlocked: 0
    LockVisual.LockAuth {
        id: auth
        configDirectory: root.step === 2 ? Quickshell.env("LOCK_TEST_BAD") : Quickshell.env("LOCK_TEST_PAM")
        onAuthenticated: { ++root.unlocked; }
    }
    Timer {
        running: true; interval: 50; repeat: true
        onTriggered: {
            if (auth.authenticating) return
            if (root.step === 0) {
                root.step = 1
                auth.submit("fixture-wrong")
            } else if (root.step === 1) {
                if (root.unlocked !== 0 || auth.errorText !== "Password rejected by PAM policy") {
                    console.error("LOCK_AUTH_FAIL wrong password", auth.errorText); Qt.quit(); return
                }
                // Test retry with the same service before switching to deny.
                root.step = 3
                auth.submit("fixture-expected")
            } else if (root.step === 3) {
                if (root.unlocked !== 1 || auth.errorText) {
                    console.error("LOCK_AUTH_FAIL correct password", auth.errorText); Qt.quit(); return
                }
                root.step = 2
                Qt.callLater(() => auth.submit("fixture-expected"))
            } else if (root.step === 2) {
                if (root.unlocked !== 1 || !auth.errorText) {
                    console.error("LOCK_AUTH_FAIL deny policy"); Qt.quit(); return
                }
                console.log("LOCK_AUTH_OK")
                Qt.quit()
            }
        }
    }
}
''')
            env = dict(os.environ, HOME=tmp, USER='intentionally-not-a-real-user',
                       XDG_CONFIG_HOME=str(root / 'config'), XDG_RUNTIME_DIR=tmp,
                       XDG_DATA_HOME=str(root / 'data'), XDG_CACHE_HOME=str(root / 'cache'),
                       XDG_STATE_HOME=str(root / 'state'), QT_QPA_PLATFORM='offscreen',
                       QT_QUICK_BACKEND='software', LOCK_TEST_PAM=str(services),
                       LOCK_TEST_BAD=str(invalid_services), QS_DISABLE_CRASH_HANDLER='1',
                       DBUS_SESSION_BUS_ADDRESS='unix:path=' + tmp + '/no-bus',
                       DBUS_SYSTEM_BUS_ADDRESS='unix:path=' + tmp + '/no-system-bus')
            for k in ('NIRI_SOCKET', 'WAYLAND_DISPLAY', 'DISPLAY'):
                env.pop(k, None)
            result = subprocess.run(['qs', '-p', entry], env=env, cwd=root,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, timeout=16)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertIn('LOCK_AUTH_OK', result.stdout)
            self.assertNotRegex(result.stdout, r'LOCK_AUTH_FAIL|TypeError|ReferenceError|Binding loop')


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
