"""Exercise the data-only schema, actual modal editor, keyboard actions and a clean v2 migration."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from qml_fixture import niri_fixture, stage_fixture

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'shell' / 'tools'))
from notification_focus import sanitize_rules


def isolated_env(home):
    env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(home / '.config'),
               XDG_CACHE_HOME=str(home / '.cache'), XDG_STATE_HOME=str(home / '.state'),
               XDG_DATA_HOME=str(home / '.local/share'), XDG_RUNTIME_DIR=str(home), QT_QPA_PLATFORM='offscreen',
               NIRI_SOCKET=str(home / 'unavailable.sock'), DBUS_SYSTEM_BUS_ADDRESS=f'unix:path={home}/no-system-bus',
               DBUS_SESSION_BUS_ADDRESS=f'unix:path={home}/no-session-bus', NO_COLOR='1')
    for key in list(env):
        if key.startswith('FENESTRA_FOCUS_') or key in ('WAYLAND_DISPLAY', 'DISPLAY'):
            env.pop(key)
    return niri_fixture(env, home)


class RuleSchemaTests(unittest.TestCase):
    def test_duplicates_disabled_invalid_and_limit(self):
        app = dict(kind='app', action='dnd', value=' chat ', enabled=True)
        variants = [dict(app, **d) for d in [dict(kind='run'), dict(action='launch'), dict(enabled=1),
                    dict(value='x\n'), dict(value='z'*129), dict(kind='bluetooth', value='any')]]
        mac = dict(kind='bluetooth', value='aa:bb:cc:dd:ee:ff', action='private', enabled=False)
        rules = sanitize_rules([*variants, 0, None, app, dict(app, value='chat'), mac, dict(mac, value=mac['value'].upper())])
        self.assertEqual(rules, [dict(app, value='chat'), dict(mac, value=mac['value'].upper())])
        self.assertEqual(sanitize_rules('yes'), [])
        self.assertEqual(len(sanitize_rules([dict(app, value=str(i)) for i in range(50)])), 32)


@unittest.skipUnless(shutil.which('qs'), 'requires Quickshell')
class FocusEditorTests(unittest.TestCase):
    def test_modal_policy_and_persistence(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            shell = shutil.copytree(ROOT / 'shell', home / '.config/quickshell')
            env = isolated_env(home)
            prefs = shell / 'notification-config.json'
            prefs.write_text(json.dumps(dict(configVersion=2, mutedApps=['Legacy'])))
            script = stage_fixture(shell, 'notification_focus_fixture.qml')
            result = subprocess.run(['qs','-p',str(script)], env=env, cwd=home, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True, timeout=12)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotIn('FAIL:', result.stdout)
            self.assertNotIn('TypeError:', result.stdout)
            self.assertEqual(result.stdout.count('PASS:'), 15, result.stdout)
            saved = json.loads(prefs.read_text())
            self.assertEqual(saved['configVersion'], 3)
            self.assertEqual(saved['focusRules'], [dict(kind='workspace', value='work', action='private', enabled=True)])
            self.assertEqual(saved['mutedApps'], ['Legacy'])
            self.assertNotIn('PRIVATE FIXTURE', prefs.read_text())
            self.assertNotIn('Fixture', prefs.read_text())
            # Restart with the saved configuration, not with synthetic history.
            script.write_text('''import QtQuick\nimport Quickshell\nimport "."\nShellRoot {
                Timer { interval: 25; running: true; repeat: true; onTriggered: {
                    const n=NotificationService; if (!n.focusRules.length) return
                    NiriService.allWorkspaces=[{name:"work",is_focused:true}]
                    console.log("RESTART", n.privateBanners, n.dnd, n.history.length, n.isMuted("Legacy")); Qt.quit()
                } } }''')
            result = subprocess.run(['qs','-p',str(script)], env=env, cwd=home, capture_output=True, text=True, timeout=8)
            self.assertIn('RESTART true false 0 true', result.stdout+result.stderr)
