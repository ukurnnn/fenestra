"""Check notification policy and keyboard actions in a disposable Quickshell."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from qml_fixture import niri_fixture


SHELL = Path(__file__).resolve().parents[1] / "shell"


@unittest.skipUnless(shutil.which("qs"), "requires Quickshell")
class NotificationTests(unittest.TestCase):
    def test_popup_policy(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            config = home / ".config"
            shell = shutil.copytree(SHELL, config / "quickshell")
            prefs = shell / "notification-config.json"
            prefs.write_text(json.dumps(dict(configVersion=2, mutedApps=["Chat"])))
            script = shell / "test.qml"
            script.write_text("""
import QtQuick
import Quickshell
import "."
import "./controlcenter"

ShellRoot {
    Timer { id: finish; interval: 300; onTriggered: Qt.quit() }
    property var service: NotificationService
    Item {
        width: 540
        height: 600
        CCNotificationsPage { id: page }
    }
    Timer {
        interval: 20
        running: true
        repeat: true
        onTriggered: {
            const n = NotificationService
            if (!n.isMuted("Chat")) return
            n.addNotification({appName: "Chat"})
            n.addNotification({appName: "Chat"})
            console.log("MUTED", n.popups.length, n.history[0].count)
            n.dismissAll()
            page.gridNavigation.itemAt(6).activate()
            n.addNotification({appName: "Chat"})
            console.log("RESTORED", n.popups.length)
            page.gridNavigation.itemAt(6).activate()
            console.log("HIDDEN", n.popups.length, n.history.length)
            n.manualDnd = true
            n.allowUrgent = true
            n.addNotification({appName: "Chat", urgency: 2})
            n.addNotification({appName: "Mail"})
            n.addNotification({appName: "Calls", urgency: 2})
            console.log("URGENT", n.popups.length, n.popups[0].appName, n.history.length)
            n.manualDnd = false
            NiriService.windows = [{app_id: "meeting"}]
            console.log("AUTO", n.dnd, n.isDndNow(), n.manualDnd)
            NiriService.windows = []
            NiriService.allWorkspaces = [{is_focused: true, name: "work"}]
            console.log("SPACE", n.focusReason)
            NiriService.allWorkspaces = []
            console.log("OFF", n.dnd, n.isDndNow())
            n.toggleAppMute("Mail")
            stop()
            finish.start()
        }
    }
}
""")
            env = dict(os.environ, HOME=tmp, XDG_CONFIG_HOME=str(config),
                       XDG_CACHE_HOME=str(home / ".cache"), XDG_STATE_HOME=str(home / ".state"),
                       XDG_DATA_HOME=str(home / ".local/share"), QT_QPA_PLATFORM="offscreen",
                       XDG_RUNTIME_DIR=tmp, NO_COLOR="1", NIRI_SOCKET=str(home / "absent-niri.sock"),
                       DBUS_SESSION_BUS_ADDRESS=f"unix:path={home}/no-session-bus",
                       DBUS_SYSTEM_BUS_ADDRESS=f"unix:path={home}/no-system-bus", FENESTRA_FOCUS_APP="meeting",
                       FENESTRA_FOCUS_WORKSPACE="work", FENESTRA_FOCUS_BLUETOOTH="",
                       FENESTRA_FOCUS_MONITOR="", FENESTRA_FOCUS_POWER="")
            niri_fixture(env, home)
            env.pop("WAYLAND_DISPLAY", None)
            env.pop("DISPLAY", None)
            result = subprocess.run(["qs", "-p", str(script)], cwd=home, env=env,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stdout)
            for expected in ["MUTED 0 2", "RESTORED 1", "HIDDEN 0 1", "URGENT 1 Calls 3",
                             "AUTO true true false", "SPACE work", "OFF false false"]:
                self.assertIn(expected, result.stdout)
            self.assertEqual(json.loads(prefs.read_text())["mutedApps"], ["Chat", "Mail"])
