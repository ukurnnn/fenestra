"""Exercise live freedesktop notification objects/actions on a private session bus, never the desktop."""
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

from test_notification_focus import ROOT, isolated_env

APP = 'org.freedesktop.Notifications'
PATH = '/org/freedesktop/Notifications'
CONFIG = '''import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "."
ShellRoot {
    NotificationServer { actionsSupported: true; onNotification: n => { NotificationService.addNotification(n); n.tracked = true } }
    IpcHandler {
        target: "fdo-test"
        function state(): string {
            return JSON.stringify(NotificationService.history.map(it => ({id:it.id, summary:it.summary,
                actions:it.actions.map(a => a.identifier), banner:NotificationService.popups.some(p => p.id === it.id)})))
        }
        function invoke(id: int, name: string): bool { return NotificationService.invokeAction(id, name) }
        function dismiss(id: int): void { NotificationService.dismiss(id) }
    }
}
'''


def probe(home):
    from gi.repository import Gio, GLib
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    observed = []
    def signal(_connection, _sender, _path, _iface, name, args, _data=None):
        observed.append((name, args.unpack()))
    bus.signal_subscribe(None, APP, None, PATH, None, Gio.DBusSignalFlags.NONE, signal)
    def ipc(*args):
        r = subprocess.run(['qs', 'ipc', 'call', 'fdo-test', *map(str, args)], cwd=home, capture_output=True, text=True, timeout=3)
        return r.stdout.strip() if r.returncode == 0 else None
    def until(op):
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            while GLib.MainContext.default().pending():
                GLib.MainContext.default().iteration(False)
            result = op()
            if result:
                return result
            time.sleep(.025)
        raise AssertionError(f'No matching state: {ipc("state")}, signals: {observed}')
    def call(method, params):
        return bus.call_sync(APP, PATH, APP, method, params, None, Gio.DBusCallFlags.NONE, 3000, None).unpack()
    def notify(summary, actions, replace=0, resident=False):
        p = ('Fixture', replace, '', summary, 'Disposable test text', actions, {'resident': GLib.Variant('b', resident)}, 0)
        return call('Notify', GLib.Variant('(susssasa{sv}i)', p))[0]
    def get(label):
        entries = json.loads(ipc('state') or '[]')
        return next((r for r in entries if r['summary'] == label), None)
    with (home / 'qs.log').open('w+') as log:
        proc = subprocess.Popen(['qs'], cwd=home, stdout=log, stderr=log)
        try:
            until(lambda: ipc('state') == '[]')
            assert 'actions' in call('GetCapabilities', None)[0]
            sid = notify('before', ['open', 'Open item'])
            internal = until(lambda: get('before'))['id']
            assert get('before')['actions'] == ['open']
            assert notify('after', ['current', 'Current item'], replace=sid) == sid
            until(lambda: (r := get('after')) and r['actions'] == ['current'])
            assert get('after')['id'] == internal and len(json.loads(ipc('state'))) == 1
            assert ipc('invoke', internal, 'open') == 'false' and get('after')
            assert ipc('invoke', internal, 'current') == 'true'
            until(lambda: ('ActionInvoked', (sid, 'current')) in observed)
            assert not get('after')
            # Resident notifications keep their actions until the app withdraws them.
            sid = notify('resident', ['view', 'Show'], resident=True)
            internal = until(lambda: get('resident'))['id']
            assert ipc('invoke', internal, 'view') == 'true'
            until(lambda: ('ActionInvoked', (sid, 'view')) in observed)
            assert get('resident')['actions'] == ['view']
            call('CloseNotification', GLib.Variant('(u)', (sid,)))
            until(lambda: (r := get('resident')) and not r['actions'] and not r['banner'])
            assert ipc('invoke', internal, 'view') == 'false'
            # Explicitly clearing a live row acknowledges dismissal to the application.
            sid = notify('clear me', [])
            row = until(lambda: get('clear me'))
            ipc('dismiss', row['id'])
            until(lambda: ('NotificationClosed', (sid, 2)) in observed)
            assert not get('clear me')
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill(); proc.wait(timeout=2)
            log.seek(0)
            print(log.read())


@unittest.skipUnless(shutil.which('qs') and shutil.which('dbus-run-session') and importlib.util.find_spec('gi'),
                     'requires Quickshell, PyGObject and a private D-Bus daemon')
class NotificationProtocolTests(unittest.TestCase):
    def test_live_action_lifecycle(self):
        with tempfile.TemporaryDirectory() as temp:
            home = Path(temp)
            shell = shutil.copytree(ROOT / 'shell', home / '.config/quickshell')
            (shell / 'shell.qml').write_text(CONFIG)
            env = isolated_env(home)
            env.pop('DBUS_SESSION_BUS_ADDRESS')
            result = subprocess.run(['dbus-run-session', '--', sys.executable, '-B', __file__, '--private-probe', temp],
                                    env=env, cwd=home, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=25)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertNotIn('TypeError:', result.stdout)


if __name__ == '__main__' and sys.argv[1:2] == ['--private-probe']:
    probe(Path(sys.argv[2]))
