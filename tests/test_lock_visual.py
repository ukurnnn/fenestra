"""Render the real lock form with no compositor lock, PAM, password or user bus."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SHELL = Path(__file__).resolve().parents[1] / 'shell'


@unittest.skipUnless(shutil.which('qs'), 'requires Quickshell')
class LockVisualTest(unittest.TestCase):
    def test_face_with_isolated_indicators(self):
        # Only the visual subtree is inserted into a normal offscreen window.
        # Never instantiate LockScreen; its real submit/unlock functions are absent.
        source = (SHELL / 'LockScreen.qml').read_text()
        face = source[source.index('                LockVisual.LockLayout {'):
                      source.index('                Connections {', source.index('                LockVisual.LockLayout {'))]
        for forbidden in ('WlSessionLock', 'PamContext', 'pam.start', 'Process {', 'unlockNow'):
            self.assertNotIn(forbidden, face)
        fixture = Path(__file__).with_name('lock-face.qml.in').read_text()
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(SHELL, home / 'config/quickshell')
            # Simulate Quickshell builds without either optional plugin. A hard
            # dependency here would fail the *compile-only* lock-entry check.
            for provider in ('LockBattery.qml', 'LockPlayback.qml'):
                (shell / 'lock' / provider).write_text('import Fenestra.MissingOptionalPlugin\nQtObject {}\n')
            entry = shell / 'lock-face.qml'
            entry.write_text(fixture.replace('import "../shell', 'import ".').replace('// TEST_FORM', face))
            frames = home / 'frames'
            frames.mkdir()
            env = dict(os.environ, HOME=tmp, USER='fenestra-fixture', XDG_CONFIG_HOME=str(home / 'config'),
                       XDG_RUNTIME_DIR=tmp, XDG_DATA_HOME=str(home / 'data'), XDG_STATE_HOME=str(home / 'state'),
                       XDG_CACHE_HOME=str(home / 'cache'), QT_QPA_PLATFORM='offscreen', QT_QUICK_BACKEND='software',
                       LOCK_FIXTURE_FRAMES=str(frames), DBUS_SESSION_BUS_ADDRESS='unix:path=' + tmp + '/no-bus',
                       DBUS_SYSTEM_BUS_ADDRESS='unix:path=' + tmp + '/no-system-bus')
            for k in ('NIRI_SOCKET', 'WAYLAND_DISPLAY', 'DISPLAY'):
                env.pop(k, None)
            res = subprocess.run(['qs', '-p', str(entry)], env=env, cwd=home, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, text=True, timeout=18)
            self.assertEqual(res.returncode, 0, res.stdout)
            self.assertNotRegex(res.stdout, r'FAIL|TypeError|ReferenceError|Binding loop|Cannot assign')
            self.assertEqual(res.stdout.count('LOCK_FRAME_OK'), 6, res.stdout)
            files = sorted(frames.glob('*.png'))
            self.assertEqual(len(files), 6)
            self.assertEqual(json.loads((shell / 'ui-style.json').read_text())['uiStyle'], 'classic')
            self.assertEqual(len({p.read_bytes() for p in files}), 6)
            if os.environ.get('FENESTRA_TEST_LOCK_FRAMES'):
                dest = Path(os.environ['FENESTRA_TEST_LOCK_FRAMES'])
                dest.mkdir(parents=True, exist_ok=True)
                for p in files:
                    shutil.copyfile(p, dest / p.name)
