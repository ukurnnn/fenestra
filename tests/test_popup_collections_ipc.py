"""Clipboard navigation and privacy on real popup layers, using only private fixtures."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

import test_bar_edges_ipc as display
import test_popup_overlays_ipc as overlays


CLIP = """
    IpcHandler {
        target: "clipRowsQA"
        function state(): string {
            return JSON.stringify({scope: root.pinnedOnly, count: root.pinCount, menu: root.toolsOpen,
                message: emptyMessage.title, selected: root.selected,
                rows: Array.from({length: rep.count}, (_, i) => {
                    const row = rep.itemAt(i)
                    return [row.type, row.Accessible.name, row.Accessible.description]
                })})
        }
        // Activate an actual keyboard-focusable control, not the filtering function.
        function scope(pinned: bool): void { scopeTabs.itemAt(pinned ? 1 : 0).forceActiveFocus(Qt.TabFocusReason) }
        function options(): void { toolsButton.forceActiveFocus(Qt.TabFocusReason) }
        function key(name: string): bool {
            const e = Qt.createQmlObject("import QtTest; TestEvent {}", clipboardBox)
            const code = {space:Qt.Key_Space,down:Qt.Key_Down,enter:Qt.Key_Return,esc:Qt.Key_Escape}[name]
            try { return e.keyClick(code, Qt.NoModifier, 0) } finally { e.destroy() }
        }
    }
"""

NOTICE = """
    IpcHandler {
        target: "noticeRowsQA"
        function state(): string {
            const card = popupColumn.children[0]
            const labels = []
            function visit(item) {
                if (!item || item.visible === false) return
                if (typeof item.text === "string" && item.text) labels.push(item.text)
                if (item.children) for (const child of item.children) visit(child)
            }
            visit(card)
            return JSON.stringify([card?.sourceLabel || "", card?.timeLabel || "", !!card?.urgent, labels])
        }
    }
"""

@unittest.skipUnless(os.getenv("FENESTRA_TEST_IPC") == "1", "requires isolated Wayland and qs")
class CollectionPopupTests(unittest.TestCase):
    def setUp(self):
        self.fixture = overlays.PopupOverlayTests('runTest')
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()
        self.sh = self.fixture.sh
        src = Path(self.sh.shell).parent
        display.inject(src / 'ClipboardMenu.qml', '    property var items: []\n', CLIP)
        display.inject(src / 'NotificationPopup.qml', '    id: root\n', NOTICE)

    def test_scopes_types_keyboard_and_hidden_reconfirmation(self):
        # Even a malformed fixture with unmasked metadata must not expose a concealed
        # row via search, its accessible description or image preview affordance.
        self.fixture.data.write_text(json.dumps([
            dict(id="1", text="https://example.invalid/reference", kind="text", pinned=True),
            dict(id="2", text="an ordinary line", kind="text", pinned=False),
            dict(id="3", text="[[ binary data 1 KiB png 80x40 ]]", kind="image", format="PNG", dimensions="80×40"),
            dict(id="4", text="synthetic-private-marker", kind="image", dimensions="123×456", hidden=True),
        ]))
        # Record only argv and a synthetic ID. The login user's clipboard is never read or written.
        home = Path(self.sh.env["HOME"])
        fake_bin = home / "copy-fixture"
        fake_bin.mkdir()
        (fake_bin / "cliphist").write_text(
            '#!/bin/sh\ntest "$1" = decode || exit 1\nprintf "%s" "$2" > "$HOME/decoded-id"\nprintf fixture\n')
        (fake_bin / "wl-copy").write_text(
            '#!/bin/sh\ncat >/dev/null\nprintf "%s" "$1" > "$HOME/copied-flag"\n')
        for tool in fake_bin.iterdir():
            tool.chmod(0o755)
        self.sh.env["PATH"] = str(fake_bin) + ":" + self.sh.env["PATH"]
        def qa(*args):
            return self.sh.call(*args, target='clipRowsQA')
        def key(name):
            self.assertEqual(qa('key', name), 'true')
        def state():
            return json.loads(qa('state'))
        with self.sh.shell_session():
            self.fixture.toggle('clipboard')
            self.fixture.await_state('clip', lambda s: s['ready'] and s['search'] and s['rows'] == 4)
            st = state()
            self.assertEqual([r[0] for r in st['rows']], ['link','text','image','hidden'])
            self.assertEqual(st['count'], 1)
            self.assertIn('PNG', st['rows'][2][2])
            self.assertIn('80×40', st['rows'][2][2])
            self.assertNotIn('private-marker', json.dumps(st))
            self.assertNotIn('123', json.dumps(st))
            qa('scope', 'true'); key('space')
            display.until(state, lambda s: s['scope'] and len(s['rows']) == 1, 'pinned keyboard filter')
            qa('scope', 'false'); key('space')
            self.fixture.await_state('clip', lambda s: s['rows'] == 4 and s['search'])
            self.sh.call('query', 'private-marker', target='clipViewQA')
            self.fixture.await_state('clip', lambda s: s['empty'] and not s['failed'])
            self.sh.call('query', '', target='clipViewQA')
            for _ in range(3): key('down')
            key('enter')
            self.fixture.await_state('clip', lambda s: s['pending'] == 'copyHidden')
            key('esc')
            self.fixture.await_state('clip', lambda s: s['shown'] and not s['pending'])
            qa('options'); key('space')
            self.assertTrue(state()['menu'])
            key('esc')
            self.assertFalse(state()['menu'])
            self.assertTrue(self.fixture.state('clip')['shown'])
            self.assertFalse((home / "decoded-id").exists(), "no clipboard decode before consent")
            key('enter')
            self.fixture.await_state('clip', lambda s: s['pending'] == 'copyHidden')
            key('enter')
            display.until(lambda: (home / "copied-flag").is_file(), bool, "confirmed synthetic copy")
            self.assertEqual((home / "decoded-id").read_text(), "4")
            self.assertEqual((home / "copied-flag").read_text(), "--sensitive")

    @unittest.skipUnless(shutil.which('gdbus'), 'needs gdbus client on the private bus')
    def test_notification_protocol_entry_redacts_all_metadata(self):
        def state():
            return json.loads(self.sh.call('state', target='noticeRowsQA'))
        with self.sh.shell_session():
            subprocess.run(['gdbus','call','--session','--dest','org.freedesktop.Notifications',
                            '--object-path','/org/freedesktop/Notifications','--method','org.freedesktop.Notifications.Notify',
                            'Synthetic fixture','0','','A test summary','This is a test body',
                            "['open','Test action']", "{'urgency': <byte 2>}", '0'],
                           env=self.sh.env, capture_output=True, check=True, timeout=4)
            st = display.until(state, lambda v: 'A test summary' in v[3], 'freedesktop event reaches visible QML')
            self.assertEqual(st[0], 'Synthetic fixture')
            self.assertRegex(st[1], r'^\d\d:\d\d$')
            self.assertTrue(st[2])
            self.assertIn('Test action', st[3])
            self.sh.call('redact', target='noticeViewQA')
            safe = display.until(state, lambda v: bool(v[0]) and v[0] != 'Synthetic fixture', 'redaction')
            self.assertEqual(safe[1:3], ['', False])
            for private in ('Synthetic fixture','A test summary','This is a test body','Test action'):
                self.assertNotIn(private, safe[3])


# TEMPORARY DIAGNOSTIC BRANCH ONLY. Never merge into product/PR.
def load_tests(loader, tests, pattern):
    import os
    if os.getenv("FENESTRA_TEST_IPC") != "1":
        return tests
    return loader.suiteClass()
