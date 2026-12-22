"""An own atomic save may echo while the next slider drag is still debounced."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import stage_fixture


@unittest.skipUnless(shutil.which('qs'), 'requires Quickshell')
class ThemeSliderTests(unittest.TestCase):
    def test_self_echo_and_external_edit(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(Path(__file__).resolve().parents[1] / 'shell', home / 'config/quickshell')
            (shell / 'ui-style.json').write_bytes((shell / 'ui-style.default.json').read_bytes())
            # Expose only the real file object's reload/wait operations, only
            # in this fixture, to deliver a watcher read at a precise moment.
            theme = shell / 'Theme.qml'
            marker = '    id: root\n'
            self.assertEqual(theme.read_text().count(marker), 1)
            theme.write_text(theme.read_text().replace(marker, marker + '    property alias qaStyleFile: uiStyleFile\n'))
            script = stage_fixture(shell, 'theme-slider.qml')
            env = dict(HOME=tmp, LANG='C.UTF-8', PATH=os.environ['PATH'], XDG_CONFIG_HOME=str(home / 'config'),
                       XDG_RUNTIME_DIR=tmp, XDG_STATE_HOME=str(home / 'state'), XDG_CACHE_HOME=str(home / 'cache'),
                       XDG_DATA_HOME=str(home / 'data'), QT_QPA_PLATFORM='offscreen', QT_QUICK_BACKEND='software',
                       DBUS_SESSION_BUS_ADDRESS='unix:path='+tmp+'/absent', FENESTRA_NO_AUTOMATION='1')
            proc = subprocess.run(['qs', '-p', str(script)], cwd=home, env=env, text=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=10)
            self.assertEqual(proc.returncode, 0, proc.stdout)
            self.assertNotRegex(proc.stdout, r'SLIDER_FAIL|TypeError|ReferenceError|Binding loop')
            self.assertIn('SLIDER_OK', proc.stdout)
